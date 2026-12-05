#define _POSIX_C_SOURCE 200809L
#define _DARWIN_C_SOURCE
#include <CommonCrypto/CommonDigest.h>
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

enum { PAGE = 16384, CAPACITY = 32 * 1024 * 1024 };
struct blob { unsigned char *data; size_t len; };
static struct blob read_blob(const char *path) {
    struct blob b = {0};
    struct stat st;
    int fd = open(path, O_RDONLY | O_NOFOLLOW);
    if (fd < 0 || fstat(fd, &st) || !S_ISREG(st.st_mode) || st.st_size <= 0 || st.st_size > CAPACITY) {
        if (fd >= 0) close(fd);
        return b;
    }
    b.len = (size_t)st.st_size; b.data = malloc(b.len);
    if (!b.data) { close(fd); b.len = 0; return b; }
    size_t off = 0;
    while (off < b.len) {
        ssize_t n = read(fd, b.data + off, b.len - off);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) { free(b.data); b.data = NULL; b.len = 0; close(fd); return b; }
        off += (size_t)n;
    }
    if (close(fd)) { free(b.data); b.data = NULL; b.len = 0; }
    return b;
}
static uint32_t le32(const unsigned char *p) {
    return (uint32_t)p[0] | (uint32_t)p[1] << 8 | (uint32_t)p[2] << 16 | (uint32_t)p[3] << 24;
}
static void put32(unsigned char *p, uint32_t n) {
    for (size_t i = 0; i < 4; ++i) p[i] = (unsigned char)(n >> (8 * i));
}
int main(int argc, char **argv) {
    if (argc != 6) { fprintf(stderr, "usage: pack-test-boot HEADER KERNEL RAMDISK SECOND OUTPUT\n"); return 2; }
    struct blob h = read_blob(argv[1]);
    struct blob p[3] = { read_blob(argv[2]), read_blob(argv[3]), read_blob(argv[4]) };
    int result = 1, fd = -1;
    unsigned char *image = NULL;
    if (!h.data || h.len != PAGE || memcmp(h.data, "ANDROID!", 8) || le32(h.data + 36) != PAGE ||
        !p[0].data || p[0].len < 40 || memcmp(p[0].data + 36, "\x18\x28\x6f\x01", 4) ||
        !p[1].data || p[1].len < 3 || memcmp(p[1].data, "\x1f\x8b\x08", 3) || !p[2].data) {
        fprintf(stderr, "Invalid boot header, kernel, ramdisk or second\n"); goto done;
    }
    size_t total = PAGE;
    for (size_t i = 0; i < 3; ++i) {
        size_t padded = (p[i].len + PAGE - 1) / PAGE * PAGE;
        if (padded > CAPACITY - total) { fprintf(stderr, "Boot partition overflow\n"); goto done; }
        total += padded;
    }
    image = calloc(1, CAPACITY);
    if (!image) goto done;
    CC_SHA1_CTX sha;
    if (!CC_SHA1_Init(&sha)) goto done;
    for (size_t i = 0; i < 3; ++i) {
        unsigned char size_bytes[4]; put32(size_bytes, (uint32_t)p[i].len);
        memcpy(h.data + 8 + 8 * i, size_bytes, sizeof(size_bytes));
        if (!CC_SHA1_Update(&sha, p[i].data, (CC_LONG)p[i].len) || !CC_SHA1_Update(&sha, size_bytes, 4)) goto done;
    }
    if (!CC_SHA1_Update(&sha, h.data + 32, 544) || !CC_SHA1_Final(h.data + 576, &sha)) goto done;
    memcpy(image, h.data, PAGE);
    size_t off = PAGE;
    for (size_t i = 0; i < 3; ++i) {
        memcpy(image + off, p[i].data, p[i].len);
        off += (p[i].len + PAGE - 1) / PAGE * PAGE;
    }
    fd = open(argv[5], O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0644);
    if (fd < 0) { perror("open output"); goto done; }
    off = 0;
    while (off < CAPACITY) {
        ssize_t n = write(fd, image + off, CAPACITY - off);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) { perror("write output"); goto done; }
        off += (size_t)n;
    }
    if (close(fd)) { fd = -1; goto done; }
    fd = -1; result = 0;
done:
    if (fd >= 0) { close(fd); unlink(argv[5]); }
    free(image); free(h.data);
    for (size_t i = 0; i < 3; ++i) free(p[i].data);
    return result;
}
