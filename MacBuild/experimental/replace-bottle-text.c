#define _POSIX_C_SOURCE 200809L
#include <errno.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <stdint.h>

#include <sys/stat.h>
#include <unistd.h>

/* Replace literal placeholders in small text files, preserving hardlinks. */
int main(int argc, char **argv) {
    if (argc < 4 || argc % 2) return 2;
    struct stat st;
    if (lstat(argv[1], &st) || !S_ISREG(st.st_mode)) return 1;
    if (st.st_size > 4 * 1024 * 1024 || st.st_size < 0) return 0;
    size_t size = (size_t)st.st_size;
    char *data = malloc(size + 1);
    if (!data) return 1;
    FILE *f = fopen(argv[1], "rb");
    if (!f || fread(data, 1, size, f) != size || fclose(f)) { free(data); return 1; }
    if (memchr(data, 0, size)) { free(data); return 0; }
    data[size] = '\0';
    int changed = 0;
    for (int i = 2; i < argc; i += 2) {
        size_t old = strlen(argv[i]), newlen = strlen(argv[i + 1]);
        if (!old) { free(data); return 2; }
        int shebang = !strcmp(argv[i], "#!/bin/sh\n") || !strcmp(argv[i], "#! /bin/sh\n") ||
                      !strcmp(argv[i], "#!\t/bin/sh\n");
        if (shebang && strncmp(data, argv[i], old)) continue;
        size_t count = 0;
        for (char *p = data; (p = strstr(p, argv[i])); p += old) {
            count++;
            if (shebang) break;
        }
        if (!count) continue;
        if (newlen > old && count > (SIZE_MAX - size - 1) / (newlen - old)) { free(data); return 1; }
        size_t nextsize = newlen >= old ? size + count * (newlen - old) : size - count * (old - newlen);
        char *next = malloc(nextsize + 1), *out = next, *start = data, *found;
        if (!next) { free(data); return 1; }
        while ((found = strstr(start, argv[i]))) {
            size_t prefix = (size_t)(found - start);
            memcpy(out, start, prefix); out += prefix;
            memcpy(out, argv[i + 1], newlen); out += newlen;
            start = found + old;
            if (shebang) break;
        }
        size_t tail = strlen(start);
        memcpy(out, start, tail + 1);
        free(data); data = next; size = nextsize; changed = 1;
    }
    if (changed) {
        if (chmod(argv[1], st.st_mode | S_IWUSR)) { free(data); return 1; }
        f = fopen(argv[1], "wb");
        if (!f) { free(data); return 1; }
        int failed = fwrite(data, 1, size, f) != size;
        if (fclose(f)) failed = 1;
        if (failed) { free(data); return 1; }
    }
    free(data);
    return 0;
}
