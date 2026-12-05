#define _DARWIN_C_SOURCE
#define _POSIX_C_SOURCE 200809L
#define _XOPEN_SOURCE 700
#include <archive.h>
#include <archive_entry.h>
#include <ctype.h>
#include <fcntl.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

/* Check a relative path, optionally relative to the parent of an entry. */
static int contained(const char *path, int depth) {
    if (!path || !*path || *path == '/') return 0;
    char *copy = strdup(path), *save = NULL;
    if (!copy) return 0;
    for (char *p = strtok_r(copy, "/", &save); p; p = strtok_r(NULL, "/", &save)) {
        if (!strcmp(p, ".")) continue;
        if (!strcmp(p, "..")) {
            if (--depth < 0) { free(copy); return 0; }
        } else {
            ++depth;
        }
    }
    free(copy);
    return 1;
}

static int entry_path(const char *path, const char *package, char *version, size_t cap,
                      int *parent_depth) {
    if (!path || !*path || *path == '/') return 0;
    char *copy = strdup(path), *save = NULL;
    if (!copy) return 0;
    int count = 0;
    for (char *p = strtok_r(copy, "/", &save); p; p = strtok_r(NULL, "/", &save)) {
        if (!strcmp(p, ".") || !strcmp(p, "..")) { free(copy); return 0; }
        if (count == 0 && strcmp(p, package)) { free(copy); return 0; }
        if (count == 1) {
            if (strlen(p) >= cap) { free(copy); return 0; }
            for (const unsigned char *q = (const unsigned char *)p; *q; ++q)
                if (!isalnum(*q) && !strchr("._+-", *q)) { free(copy); return 0; }
            if (*version && strcmp(version, p)) { free(copy); return 0; }
            strcpy(version, p);
        }
        ++count;
    }
    free(copy);
    if (!count) return 0;
    *parent_depth = count - 1;
    return 1;
}

/* Walk the target without following any symlink, including intermediate
 * directories. The archive path has already been checked for package,
 * version and traversal. The hardlink target must be an existing regular
 * file extracted earlier in this private directory. */
static int regular_beneath(const char *path) {
    char *copy = strdup(path), *save = NULL;
    if (!copy) return 0;
    int fd = open(".", O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    if (fd < 0) { free(copy); return 0; }
    int ok = 0;
    for (char *p = strtok_r(copy, "/", &save); p;) {
        char *next = strtok_r(NULL, "/", &save);
        if (!strcmp(p, ".") || !strcmp(p, "..")) break;
        int flags = O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK;
        if (next) flags |= O_DIRECTORY;
        int child = openat(fd, p, flags);
        if (child < 0) break;
        close(fd);
        fd = child;
        if (!next) {
            struct stat st;
            ok = fstat(fd, &st) == 0 && S_ISREG(st.st_mode);
        }
        p = next;
    }
    close(fd);
    free(copy);
    return ok;
}

int main(int argc, char **argv) {
    if (argc != 4) {
        fprintf(stderr, "Usage: extract-homebrew-bottle ARCHIVE DESTINATION PACKAGE\n");
        return 2;
    }
    for (const unsigned char *p = (const unsigned char *)argv[3]; *p; ++p)
        if (!isalnum(*p) && !strchr("+_.@-", *p)) return 2;
    if (!*argv[3] || !isalnum((unsigned char)*argv[3])) return 2;
    struct archive *in = archive_read_new(), *out = archive_write_disk_new();
    if (!in || !out) return 1;
    archive_read_support_filter_gzip(in);
    archive_read_support_format_tar(in);
    if (archive_read_open_filename(in, argv[1], 10240) != ARCHIVE_OK) {
        fprintf(stderr, "Cannot open archive: %s\n", archive_error_string(in));
        return 1;
    }
    if (chdir(argv[2]) != 0) { perror("chdir"); return 1; }
    int flags = ARCHIVE_EXTRACT_PERM | ARCHIVE_EXTRACT_TIME | ARCHIVE_EXTRACT_NO_OVERWRITE |
                ARCHIVE_EXTRACT_SECURE_NODOTDOT | ARCHIVE_EXTRACT_SECURE_NOABSOLUTEPATHS |
                ARCHIVE_EXTRACT_SECURE_SYMLINKS;
    if (archive_write_disk_set_options(out, flags) != ARCHIVE_OK) return 1;
    char version[256] = "";
    struct archive_entry *entry;
    int rc;
    while ((rc = archive_read_next_header(in, &entry)) == ARCHIVE_OK) {
        const char *path = archive_entry_pathname(entry);
        const char *sym = archive_entry_symlink(entry);
        const char *hard = archive_entry_hardlink(entry);
        int depth = 0;
        if (!entry_path(path, argv[3], version, sizeof(version), &depth)) {
            fprintf(stderr, "Unsafe or unexpected archive path\n"); return 1;
        }
        /* Homebrew's optional LLVM link intentionally escapes its cellar. */
        size_t len = strlen(path);
        if (!strncmp(argv[3], "llvm@", 5) && sym && len >= 10 &&
            !strcmp(path + len - 10, "/etc/clang") && !strcmp(sym, "../../../../etc/clang")) {
            archive_read_data_skip(in);
            continue;
        }
        if ((sym && !contained(sym, depth)) || (hard && !contained(hard, 0))) {
            fprintf(stderr, "Archive link escapes destination: %s\n", path); return 1;
        }
        if (hard) {
            char link_version[256];
            int link_depth;
            memcpy(link_version, version, sizeof(link_version));
            if (sym || !entry_path(hard, argv[3], link_version, sizeof(link_version), &link_depth) ||
                link_depth < 2 || !regular_beneath(hard)) {
                fprintf(stderr, "Unsafe or missing hardlink target: %s\n", path); return 1;
            }
        }
        mode_t type = archive_entry_filetype(entry);
        if (type != AE_IFREG && type != AE_IFDIR && type != AE_IFLNK && !(hard && type == 0)) {
            fprintf(stderr, "Unsupported archive entry: %s\n", path); return 1;
        }
        if (type != AE_IFLNK) archive_entry_set_perm(entry, archive_entry_perm(entry) & 0755);
        if (archive_write_header(out, entry) != ARCHIVE_OK) {
            fprintf(stderr, "Cannot extract %s: %s\n", path, archive_error_string(out)); return 1;
        }
        const void *buffer;
        size_t size;
        la_int64_t offset;
        int read_result;
        while ((read_result = archive_read_data_block(in, &buffer, &size, &offset)) == ARCHIVE_OK) {
            if (archive_write_data_block(out, buffer, size, offset) != ARCHIVE_OK) {
                fprintf(stderr, "Cannot write %s: %s\n", path, archive_error_string(out)); return 1;
            }
        }
        if (read_result != ARCHIVE_EOF || archive_write_finish_entry(out) != ARCHIVE_OK) {
            fprintf(stderr, "Cannot finish %s\n", path); return 1;
        }
    }
    if (rc != ARCHIVE_EOF || !*version || archive_write_close(out) != ARCHIVE_OK) {
        fprintf(stderr, "Incomplete archive or missing package version\n"); return 1;
    }
    archive_read_free(in);
    archive_write_free(out);
    printf("%s/%s\n", argv[3], version);
    return 0;
}
