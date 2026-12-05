#define _POSIX_C_SOURCE 200809L
#ifdef __APPLE__
#define _DARWIN_C_SOURCE
#endif
#include <archive.h>
#include <archive_entry.h>
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static int match(const char *path) {
    if (!path || *path == '/') return 0;
    char *copy = strdup(path), *save = NULL;
    if (!copy) return 0;
    const char *want[] = {"llvm", NULL, "lib", "clang", NULL, "lib", "darwin", "libclang_rt.asan_osx_dynamic.dylib"};
    size_t i = 0;
    for (char *p = strtok_r(copy, "/", &save); p; p = strtok_r(NULL, "/", &save), ++i) {
        if (i >= 8 || !*p || !strcmp(p, ".") || !strcmp(p, "..") || (want[i] && strcmp(want[i], p))) { free(copy); return 0; }
    }
    free(copy); return i == 8;
}
int main(int argc, char **argv) {
    if (argc != 3) { fprintf(stderr, "usage: extract-macos-asan ARCHIVE NEW_OUTPUT\n"); return 2; }
    struct archive *in = archive_read_new();
    if (!in) return 1;
    archive_read_support_filter_gzip(in); archive_read_support_format_tar(in);
    if (archive_read_open_filename(in, argv[1], 10240) != ARCHIVE_OK) { archive_read_free(in); return 1; }
    struct archive_entry *entry; int rc, found = 0, out = -1, created = 0, ok = 1;
    while ((rc = archive_read_next_header(in, &entry)) == ARCHIVE_OK) {
        if (!match(archive_entry_pathname(entry))) { if (archive_read_data_skip(in) != ARCHIVE_OK) { ok = 0; break; } continue; }
        if (++found != 1 || archive_entry_filetype(entry) != AE_IFREG || archive_entry_symlink(entry) ||
            archive_entry_hardlink(entry) || archive_entry_size(entry) <= 0 || archive_entry_size(entry) > 64 * 1024 * 1024) { ok = 0; break; }
        out = open(argv[2], O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0644);
        if (out < 0) { ok = 0; break; }
        created = 1;
        char buffer[65536]; la_ssize_t n; size_t total = 0;
        while ((n = archive_read_data(in, buffer, sizeof(buffer))) > 0) {
            size_t off = 0; total += (size_t)n;
            if (total > 64 * 1024 * 1024) { ok = 0; break; }
            while (off < (size_t)n) {
                ssize_t w = write(out, buffer + off, (size_t)n - off);
                if (w < 0 && errno == EINTR) continue;
                if (w <= 0) { ok = 0; break; }
                off += (size_t)w;
            }
            if (!ok) break;
        }
        if (n < 0 || total != (size_t)archive_entry_size(entry)) ok = 0;
        if (close(out)) ok = 0;
        out = -1;
        if (!ok) break;
    }
    if (rc != ARCHIVE_EOF || found != 1 || archive_read_close(in) != ARCHIVE_OK) ok = 0;
    archive_read_free(in);
    if (out >= 0) close(out);
    if (!ok && created) unlink(argv[2]);
    if (!ok) fprintf(stderr, "Invalid LLVM ASan runtime archive\n");
    return ok ? 0 : 1;
}
