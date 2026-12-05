#define _POSIX_C_SOURCE 200809L
#ifdef __APPLE__
#define _DARWIN_C_SOURCE
#endif
#include <archive.h>
#include <archive_entry.h>
#include <errno.h>
#include <fcntl.h>
#include <fts.h>
#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

struct path_list { char **v; size_t n; };
struct link { dev_t dev; ino_t ino; char *name; };
static int compare_paths(const void *a, const void *b) { return strcmp(*(char * const *)a, *(char * const *)b); }
static int append(struct path_list *list, const char *path) {
    char **p = realloc(list->v, (list->n + 1) * sizeof(*p));
    if (!p) return 0;
    list->v = p; p[list->n] = strdup(path);
    if (!p[list->n]) return 0;
    ++list->n; return 1;
}
/* libarchive assigns local names to GNU LongLink headers; tarfile leaves them empty. */
static int normalise_long_headers(int fd, off_t length) {
    off_t pos = 0;
    while (pos + 512 <= length) {
        unsigned char header[512];
        if (pread(fd, header, sizeof(header), pos) != (ssize_t)sizeof(header)) return 0;
        if (!header[0]) break;
        char number[13]; memcpy(number, header + 124, 12); number[12] = 0;
        char *end = NULL; errno = 0; unsigned long long size = strtoull(number, &end, 8);
        if (errno || end == number || size > (unsigned long long)length || size > UINT64_MAX - 511) return 0;
        if ((header[156] == 'L' || header[156] == 'K') && !memcmp(header, "././@LongLink", 13)) {
            memset(header + 265, 0, 64);
            memset(header + 148, ' ', 8);
            unsigned sum = 0; for (size_t i = 0; i < sizeof(header); ++i) sum += header[i];
            char checksum[8]; if (snprintf(checksum, sizeof(checksum), "%06o", sum) != 6) return 0;
            memcpy(header + 148, checksum, 6); header[154] = 0; header[155] = ' ';
            if (pwrite(fd, header, sizeof(header), pos) != (ssize_t)sizeof(header)) return 0;
        }
        unsigned long long advance = 512 + ((size + 511) / 512) * 512;
        if (advance > (unsigned long long)(length - pos)) return 0;
        pos += (off_t)advance;
    }
    return 1;
}
static int compress_xz(int input, off_t size, int output) {
    struct archive *a = archive_write_new(); struct archive_entry *entry = NULL; int ok = 0;
    if (!a || archive_write_set_format_raw(a) != ARCHIVE_OK || archive_write_add_filter_xz(a) != ARCHIVE_OK ||
        archive_write_set_bytes_per_block(a, 10240) != ARCHIVE_OK || archive_write_set_bytes_in_last_block(a, 1) != ARCHIVE_OK ||
        archive_write_open_fd(a, output) != ARCHIVE_OK) goto done;
    entry = archive_entry_new(); if (!entry) goto done;
    archive_entry_set_pathname(entry, "kheaders.tar"); archive_entry_set_filetype(entry, AE_IFREG);
    archive_entry_set_perm(entry, 0644); archive_entry_set_size(entry, size);
    if (archive_write_header(a, entry) != ARCHIVE_OK || lseek(input, 0, SEEK_SET) < 0) goto done;
    char buffer[65536]; off_t left = size;
    while (left > 0) {
        size_t want = left < (off_t)sizeof(buffer) ? (size_t)left : sizeof(buffer);
        ssize_t n = read(input, buffer, want);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) goto done;
        size_t off = 0;
        while (off < (size_t)n) { la_ssize_t w = archive_write_data(a, buffer + off, (size_t)n - off); if (w <= 0) goto done; off += (size_t)w; }
        left -= n;
    }
    if (archive_write_finish_entry(a) != ARCHIVE_OK || archive_write_close(a) != ARCHIVE_OK) goto done;
    ok = 1;
done:
    if (entry) archive_entry_free(entry);
    if (a) archive_write_free(a);
    return ok;
}
static int add_file(struct archive *out, const char *root, const char *relative, int64_t timestamp,
                    struct link **links, size_t *links_n) {
    size_t rlen = strlen(root), nlen = strlen(relative), cap = rlen + nlen + 4;
    char *full = malloc(cap), *name = malloc(nlen + 3), *target = NULL;
    struct archive_entry *entry = NULL; int fd = -1, ok = 0;
    if (!full || !name) goto done;
    if (*relative) { snprintf(full, cap, "%s/%s", root, relative); snprintf(name, nlen + 3, "./%s", relative); }
    else { snprintf(full, cap, "%s", root); strcpy(name, "."); }
    struct stat st;
    if (lstat(full, &st)) goto done;
    entry = archive_entry_new(); if (!entry) goto done;
    archive_entry_copy_stat(entry, &st);
    archive_entry_set_pathname(entry, name);
    archive_entry_set_uid(entry, 0); archive_entry_set_gid(entry, 0);
    archive_entry_set_uname(entry, ""); archive_entry_set_gname(entry, "");
    archive_entry_set_mtime(entry, timestamp, 0);
    archive_entry_set_perm(entry, S_ISDIR(st.st_mode) || (st.st_mode & 0111) ? 0755 : 0644);
    int hardlink = 0;
    if (S_ISLNK(st.st_mode)) {
        size_t size = st.st_size > 0 ? (size_t)st.st_size + 1 : 4096;
        if (size > 1024 * 1024) goto done;
        target = malloc(size + 1); if (!target) goto done;
        ssize_t n = readlink(full, target, size);
        if (n < 0 || (size_t)n >= size) goto done;
        target[n] = 0; archive_entry_set_symlink(entry, target); archive_entry_set_size(entry, 0);
    } else if (S_ISREG(st.st_mode)) {
        if (st.st_nlink > 1) {
            for (size_t i = 0; i < *links_n; ++i) if ((*links)[i].dev == st.st_dev && (*links)[i].ino == st.st_ino) {
                archive_entry_set_hardlink(entry, (*links)[i].name); archive_entry_set_size(entry, 0); hardlink = 1; break;
            }
            if (!hardlink) {
                struct link *p = realloc(*links, (*links_n + 1) * sizeof(**links));
                if (!p) goto done;
                *links = p; p[*links_n].name = strdup(name); if (!p[*links_n].name) goto done;
                p[*links_n].dev = st.st_dev; p[*links_n].ino = st.st_ino; ++*links_n;
            }
        }
        if (!hardlink) { fd = open(full, O_RDONLY | O_NOFOLLOW); if (fd < 0) goto done; }
    } else if (!(S_ISDIR(st.st_mode) || S_ISFIFO(st.st_mode) || S_ISCHR(st.st_mode) || S_ISBLK(st.st_mode))) goto done;
    if (archive_write_header(out, entry) != ARCHIVE_OK) goto done;
    if (fd >= 0) {
        char buffer[65536]; off_t left = st.st_size;
        while (left > 0) {
            size_t amount = left < (off_t)sizeof(buffer) ? (size_t)left : sizeof(buffer);
            ssize_t n = read(fd, buffer, amount);
            if (n < 0 && errno == EINTR) continue;
            if (n <= 0) goto done;
            size_t off = 0;
            while (off < (size_t)n) { la_ssize_t w = archive_write_data(out, buffer + off, (size_t)n - off); if (w <= 0) goto done; off += (size_t)w; }
            left -= n;
        }
    }
    if (archive_write_finish_entry(out) != ARCHIVE_OK) goto done;
    ok = 1;
done:
    if (!ok) fprintf(stderr, "Cannot archive kernel header: %s (%s)\n", relative, archive_error_string(out) ? archive_error_string(out) : "I/O error");
    if (fd >= 0) close(fd);
    if (entry) archive_entry_free(entry);
    free(full); free(name); free(target); return ok;
}
int main(int argc, char **argv) {
    if (argc != 4) { fprintf(stderr, "usage: archive-kheaders ROOT NEW_OUTPUT UNIX_TIMESTAMP\n"); return 2; }
    char *end; errno = 0; long long timestamp = strtoll(argv[3], &end, 10);
    if (errno || *end || end == argv[3] || timestamp < 0) return 2;
    char *root = realpath(argv[1], NULL); if (!root) return 1;
    size_t n = strlen(root); char *check = malloc(n + 24);
    if (!check) { free(root); return 1; }
    sprintf(check, "%s/include/linux/module.h", root);
    struct stat st;
    if (stat(check, &st) || !S_ISREG(st.st_mode)) { fprintf(stderr, "missing kernel headers\n"); free(check); free(root); return 1; }
    free(check);
    char *paths[] = { root, NULL };
    FTS *tree = fts_open(paths, FTS_PHYSICAL | FTS_NOCHDIR, NULL);
    struct path_list list = {0}; int ok = tree && append(&list, "");
    FTSENT *item;
    while (ok) {
        errno = 0;
        item = fts_read(tree);
        if (!item) { if (errno) ok = 0; break; }
        if (item->fts_info == FTS_DP) continue;
        if (item->fts_info == FTS_ERR || item->fts_info == FTS_DNR || item->fts_info == FTS_NS) { ok = 0; break; }
        if (item->fts_level == 0) continue;
        if (!strncmp(item->fts_name, ".__afs", 6) || !strncmp(item->fts_name, ".nfs", 4)) continue;
        if (strncmp(item->fts_path, root, n) || item->fts_path[n] != '/' || !append(&list, item->fts_path + n + 1)) ok = 0;
    }
    if (tree && fts_close(tree)) ok = 0;
    if (ok && list.n > 1) qsort(list.v + 1, list.n - 1, sizeof(*list.v), compare_paths);
    int fd = -1, raw_fd = -1; struct archive *out = NULL; struct link *links = NULL; size_t links_n = 0;
    char *raw_path = malloc(strlen(argv[2]) + 24);
    if (!raw_path) ok = 0;
    else { sprintf(raw_path, "%s.raw.XXXXXXXX", argv[2]); raw_fd = mkstemp(raw_path); if (raw_fd < 0) ok = 0; }
    if (ok) { fd = open(argv[2], O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0644); if (fd < 0) ok = 0; }
    if (ok) {
        out = archive_write_new();
        if (!out || archive_write_set_format_gnutar(out) != ARCHIVE_OK ||
            archive_write_set_bytes_per_block(out, 10240) != ARCHIVE_OK || archive_write_set_bytes_in_last_block(out, 10240) != ARCHIVE_OK ||
            archive_write_open_fd(out, raw_fd) != ARCHIVE_OK) ok = 0;
    }
    for (size_t i = 0; ok && i < list.n; ++i) ok = add_file(out, root, list.v[i], timestamp, &links, &links_n);
    if (out) { if (archive_write_close(out) != ARCHIVE_OK) ok = 0; archive_write_free(out); }
    struct stat raw_stat;
    if (ok && (fstat(raw_fd, &raw_stat) || raw_stat.st_size <= 0 || raw_stat.st_size % 10240 ||
               !normalise_long_headers(raw_fd, raw_stat.st_size) || !compress_xz(raw_fd, raw_stat.st_size, fd))) ok = 0;
    if (fd >= 0 && close(fd)) ok = 0;
    if (raw_fd >= 0) { close(raw_fd); unlink(raw_path); }
    free(raw_path);
    if (!ok && fd >= 0) unlink(argv[2]);
    for (size_t i = 0; i < list.n; ++i) free(list.v[i]); free(list.v);
    for (size_t i = 0; i < links_n; ++i) free(links[i].name); free(links); free(root);
    return ok ? 0 : 1;
}
