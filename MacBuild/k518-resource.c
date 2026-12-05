#define _POSIX_C_SOURCE 200809L
#ifdef __APPLE__
#define _DARWIN_C_SOURCE
#endif
#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

enum { LIMIT = 32 * 1024 * 1024, SECTOR = 512 };
static unsigned char *read_all(const char *path, size_t *len) {
    int fd = open(path, O_RDONLY | O_NOFOLLOW);
    struct stat st;
    if (fd < 0 || fstat(fd, &st) || !S_ISREG(st.st_mode) || st.st_size <= 0 || st.st_size > LIMIT) {
        if (fd >= 0) close(fd);
        return NULL;
    }
    *len = (size_t)st.st_size;
    unsigned char *p = malloc(*len);
    if (!p) { close(fd); return NULL; }
    size_t off = 0;
    while (off < *len) {
        ssize_t n = read(fd, p + off, *len - off);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) { free(p); close(fd); return NULL; }
        off += (size_t)n;
    }
    if (close(fd)) { free(p); return NULL; }
    return p;
}
static uint32_t be32(const unsigned char *p) {
    return (uint32_t)p[0] << 24 | (uint32_t)p[1] << 16 | (uint32_t)p[2] << 8 | p[3];
}
static uint32_t le32(const unsigned char *p) {
    return (uint32_t)p[3] << 24 | (uint32_t)p[2] << 16 | (uint32_t)p[1] << 8 | p[0];
}
static void put_le32(unsigned char *p, uint32_t n) {
    for (size_t i = 0; i < 4; ++i) p[i] = (unsigned char)(n >> (8 * i));
}
static int write_all(const char *path, const unsigned char *p, size_t len) {
    int fd = open(path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0644);
    if (fd < 0) return -1;
    while (len) {
        ssize_t n = write(fd, p, len);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) { close(fd); return -1; }
        p += (size_t)n; len -= (size_t)n;
    }
    return close(fd);
}
int main(int argc, char **argv) {
    if (argc == 6 && !strcmp(argv[1], "create")) {
        const char *names[] = { "rk-kernel.dtb", "logo.bmp", "logo_kernel.bmp" };
        size_t capacity = 16 * 1024 * 1024, pos = 4 * SECTOR;
        unsigned char *image = calloc(1, capacity);
        if (!image) return 1;
        memcpy(image, "RSCE", 4);
        image[8] = 1; image[9] = 1; image[10] = 1; put_le32(image + 12, 3);
        for (size_t i = 0; i < 3; ++i) {
            size_t len = 0;
            unsigned char *data = read_all(argv[i + 2], &len);
            if (!data || len > UINT32_MAX || pos > capacity || len > capacity - pos ||
                len > SIZE_MAX - (SECTOR - 1)) { free(data); free(image); return 1; }
            unsigned char *entry = image + (i + 1) * SECTOR;
            memcpy(entry, "ENTR", 4); memcpy(entry + 4, names[i], strlen(names[i]));
            put_le32(entry + 260, (uint32_t)(pos / SECTOR));
            put_le32(entry + 264, (uint32_t)len);
            memcpy(image + pos, data, len); free(data);
            size_t padded = (len + SECTOR - 1) / SECTOR * SECTOR;
            if (padded > capacity - pos) { free(image); return 1; }
            pos += padded;
        }
        int rc = write_all(argv[5], image, capacity);
        free(image); return rc ? 1 : 0;
    }
    if (!((argc == 4 && !strcmp(argv[1], "extract")) ||
          (argc == 5 && !strcmp(argv[1], "replace")))) {
        fprintf(stderr, "usage: k518-resource extract RESOURCE OUTPUT | replace RESOURCE DTB OUTPUT | create DTB LOGO LOGO_KERNEL OUTPUT\n"); return 2;
    }
    size_t len = 0, dtb_len = 0;
    unsigned char *resource = read_all(argv[2], &len), *dtb = NULL;
    int status = 1;
    if (!resource) goto out;
    if (!strcmp(argv[1], "extract")) {
        size_t off = 4 * SECTOR;
        if (len < off + 8 || be32(resource + off) != 0xd00dfeed) goto out;
        size_t size = be32(resource + off + 4);
        if (size < 8 || size > len - off) goto out;
        if (write_all(argv[3], resource + off, size)) goto out;
    } else {
        size_t entry = SECTOR;
        dtb = read_all(argv[3], &dtb_len);
        if (!dtb || len < entry + 268 || memcmp(resource, "RSCE", 4) ||
            memcmp(resource + entry, "ENTRrk-kernel.dtb\0", 18)) goto out;
        size_t sector = le32(resource + entry + 260), old_size = le32(resource + entry + 264);
        if (sector > SIZE_MAX / SECTOR) goto out;
        size_t off = sector * SECTOR;
        if (off > len || old_size > len - off || dtb_len > old_size || dtb_len > UINT32_MAX) goto out;
        memset(resource + off, 0, old_size);
        memcpy(resource + off, dtb, dtb_len);
        uint32_t size = (uint32_t)dtb_len;
        for (size_t i = 0; i < 4; ++i) resource[entry + 264 + i] = (unsigned char)(size >> (8 * i));
        if (write_all(argv[4], resource, len)) goto out;
    }
    status = 0;
out:
    if (status) fprintf(stderr, "Invalid K518 resource or inaccessible output\n");
    free(dtb); free(resource); return status;
}
