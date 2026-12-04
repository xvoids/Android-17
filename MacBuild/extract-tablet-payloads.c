/* Extract fixed signed-envelope payloads for source rebuild comparison.
 * Authenticity must be checked by the caller against the trusted anchor. */
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

enum { MANIFEST_SIZE = 200, SIGNATURE_SIZE = 384, MAX_INPUT = 128 * 1024 * 1024 };

static unsigned char *read_file(const char *path, size_t *length) {
    int fd = open(path, O_RDONLY | O_NOFOLLOW);
    struct stat st;
    if (fd < 0 || fstat(fd, &st) || !S_ISREG(st.st_mode) || st.st_size < 1 || st.st_size > MAX_INPUT) {
        if (fd >= 0) close(fd);
        return NULL;
    }
    *length = (size_t)st.st_size;
    unsigned char *data = malloc(*length);
    if (!data) { close(fd); return NULL; }
    size_t off = 0;
    while (off < *length) {
        ssize_t n = read(fd, data + off, *length - off);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) { free(data); close(fd); return NULL; }
        off += (size_t)n;
    }
    if (close(fd)) { free(data); return NULL; }
    return data;
}

static uint32_t be32(const unsigned char *p) {
    return ((uint32_t)p[0] << 24) | ((uint32_t)p[1] << 16) | ((uint32_t)p[2] << 8) | p[3];
}

static int write_all(int fd, const unsigned char *data, size_t size) {
    while (size) {
        ssize_t n = write(fd, data, size);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) return -1;
        data += n; size -= (size_t)n;
    }
    return 0;
}

int main(int argc, char **argv) {
    if (argc != 5) { fprintf(stderr, "usage: extract-tablet-payloads INSTALLER MANIFEST SIGNATURE EMPTY_DIR\n"); return 2; }
    size_t ilen = 0, mlen = 0, slen = 0;
    unsigned char *installer = read_file(argv[1], &ilen);
    unsigned char *manifest = read_file(argv[2], &mlen);
    unsigned char *signature = read_file(argv[3], &slen);
    int dir = open(argv[4], O_RDONLY | O_DIRECTORY | O_NOFOLLOW);
    if (!installer || !manifest || !signature || dir < 0 || mlen != MANIFEST_SIZE ||
        slen != SIGNATURE_SIZE || memcmp(manifest, "TBLBND1\n", 8)) goto fail;
    size_t pos = 0, matches = 0;
    for (size_t i = 0; i + MANIFEST_SIZE + SIGNATURE_SIZE <= ilen; ++i) {
        if (installer[i] == manifest[0] && !memcmp(installer + i, manifest, MANIFEST_SIZE) &&
            !memcmp(installer + i + MANIFEST_SIZE, signature, SIGNATURE_SIZE)) {
            pos = i + MANIFEST_SIZE + SIGNATURE_SIZE; ++matches;
        }
    }
    if (matches != 1) goto fail;
    size_t offsets[4], sizes[4];
    for (size_t i = 0; i < 4; ++i) {
        const unsigned char *entry = manifest + 40 + i * 40;
        sizes[i] = be32(entry + 4);
        if (be32(entry) != i + 1 || !sizes[i] || sizes[i] > ilen - pos) goto fail;
        offsets[i] = pos; pos += sizes[i];
    }
    for (size_t i = 0; i < 4; ++i) {
        char name[16]; snprintf(name, sizeof name, "payload-%zu", i + 1);
        int fd = openat(dir, name, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0600);
        if (fd < 0) goto fail;
        int error = write_all(fd, installer + offsets[i], sizes[i]);
        if (close(fd) || error) goto fail;
    }
    close(dir); free(installer); free(manifest); free(signature);
    puts("Extracted four payloads; caller must verify signature and hashes.");
    return 0;
fail:
    fprintf(stderr, "Invalid or inaccessible Tablet Client envelope\n");
    if (dir >= 0) close(dir);
    free(installer); free(manifest); free(signature);
    return 1;
}
