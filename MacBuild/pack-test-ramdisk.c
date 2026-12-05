#define _POSIX_C_SOURCE 200809L
#ifdef __APPLE__
#define _DARWIN_C_SOURCE
#endif
#include <errno.h>
#include <fcntl.h>
#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>

enum { MAX_FILE = 64 * 1024 * 1024 };
static int number(const char *s, uint32_t *out) {
    char *end = NULL; errno = 0;
    if (!*s || *s == '-') return 0;
    unsigned long long n = strtoull(s, &end, 10);
    if (errno || *end || n > UINT32_MAX) return 0;
    *out = (uint32_t)n; return 1;
}
static int pad(FILE *out, size_t *pos) {
    static const char zero[4] = {0};
    size_t n = (4 - *pos % 4) % 4;
    if (fwrite(zero, 1, n, out) != n) return 0;
    *pos += n; return 1;
}
static unsigned char *read_payload(const char *path, size_t *size, uint32_t type) {
    int fd = open(path, O_RDONLY | O_NOFOLLOW); struct stat st;
    if (fd < 0 || fstat(fd, &st) || !S_ISREG(st.st_mode) || st.st_size < 0 || st.st_size > MAX_FILE) {
        if (fd >= 0) close(fd); return NULL;
    }
    *size = (size_t)st.st_size;
    unsigned char *data = malloc(*size ? *size : 1);
    if (!data) { close(fd); return NULL; }
    size_t off = 0;
    while (off < *size) {
        ssize_t n = read(fd, data + off, *size - off);
        if (n < 0 && errno == EINTR) continue;
        if (n <= 0) { free(data); close(fd); return NULL; }
        off += (size_t)n;
    }
    if (close(fd)) { free(data); return NULL; }
    if (type && (*size < 20 || memcmp(data, "\177ELF\1\1", 6) ||
                 data[16] != type || data[17] != 0 || data[18] != 40 || data[19] != 0)) {
        free(data); return NULL;
    }
    return data;
}
int main(int argc, char **argv) {
    if (argc != 3) { fprintf(stderr, "usage: pack-test-ramdisk MANIFEST OUTPUT\n"); return 2; }
    FILE *manifest = fopen(argv[1], "r");
    if (!manifest) return 1;
    int fd = open(argv[2], O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0644);
    FILE *out = fd < 0 ? NULL : fdopen(fd, "wb");
    if (!out) { fclose(manifest); if (fd >= 0) { close(fd); unlink(argv[2]); } return 1; }
    char *line = NULL; size_t cap = 0, pos = 0, rows = 0; int ok = 1, trailer = 0;
    while (ok && getline(&line, &cap, manifest) >= 0) {
        size_t n = strlen(line);
        if (!n || line[n-1] != '\n' || trailer) { ok = 0; break; }
        line[--n] = 0;
        char *col[13], *cur = line;
        for (size_t i = 0; i < 12; ++i) {
            col[i] = cur; cur = strchr(cur, '\t');
            if (!cur) { ok = 0; break; }
            *cur++ = 0;
        }
        if (!ok) break;
        col[12] = cur;
        if (strchr(cur, '\t') || !*col[0] || strlen(col[0]) > 4095) { ok = 0; break; }
        uint32_t fields[13] = {0}, elf = 0;
        for (size_t i = 0; i < 10; ++i) if (!number(col[i+1], &fields[i < 6 ? i : i+1])) { ok = 0; break; }
        if (!ok || !number(col[11], &elf) || elf > 2) { ok = 0; break; }
        size_t size = 0; unsigned char *data = NULL;
        if ((fields[1] & 0170000) == 0100000) {
            data = read_payload(col[12], &size, elf);
            if (!data || size > UINT32_MAX) { free(data); ok = 0; break; }
        } else if (strcmp(col[12], "-") || elf) { ok = 0; break; }
        fields[6] = (uint32_t)size; fields[11] = (uint32_t)strlen(col[0]) + 1; fields[12] = 0;
        char header[111]; int len = snprintf(header, sizeof(header), "070701%08" PRIX32 "%08" PRIX32 "%08" PRIX32 "%08" PRIX32 "%08" PRIX32 "%08" PRIX32 "%08" PRIX32 "%08" PRIX32 "%08" PRIX32 "%08" PRIX32 "%08" PRIX32 "%08" PRIX32 "%08" PRIX32,
            fields[0],fields[1],fields[2],fields[3],fields[4],fields[5],fields[6],fields[7],fields[8],fields[9],fields[10],fields[11],fields[12]);
        if (len != 110 || fwrite(header, 1, 110, out) != 110 || fwrite(col[0], 1, fields[11], out) != fields[11]) ok = 0;
        pos += 110 + fields[11];
        if (ok && !pad(out, &pos)) ok = 0;
        if (ok && size && fwrite(data, 1, size, out) != size) ok = 0;
        pos += size; free(data);
        if (ok && !pad(out, &pos)) ok = 0;
        trailer = !strcmp(col[0], "TRAILER!!!"); rows++;
    }
    if (ferror(manifest) || !rows || !trailer) ok = 0;
    free(line);
    if (fclose(manifest)) ok = 0;
    if (fclose(out)) ok = 0;
    if (!ok) { unlink(argv[2]); fprintf(stderr, "Invalid ramdisk manifest or payload\n"); return 1; }
    return 0;
}
