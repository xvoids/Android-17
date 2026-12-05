#define _POSIX_C_SOURCE 200809L
#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* Read NUL-separated paths, emit only Mach-O files as NUL-separated paths. */
int main(void) {
    char *path = NULL;
    size_t capacity = 0;
    ssize_t n;
    while ((n = getdelim(&path, &capacity, '\0', stdin)) >= 0) {
        if (n < 2 || path[n-1] != '\0') { free(path); return 1; }
        FILE *f = fopen(path, "rb");
        if (!f) { perror(path); free(path); return 1; }
        unsigned char h[8] = {0};
        size_t count = fread(h, 1, sizeof(h), f);
        int failed = ferror(f);
        if (fclose(f)) failed = 1;
        if (failed) { perror(path); free(path); return 1; }
        int match = count >= 4 &&
            ((h[0] == 0xcf && h[1] == 0xfa && h[2] == 0xed && h[3] == 0xfe) ||
             (h[0] == 0xce && h[1] == 0xfa && h[2] == 0xed && h[3] == 0xfe) ||
             (h[0] == 0xfe && h[1] == 0xed && h[2] == 0xfa && (h[3] == 0xcf || h[3] == 0xce)));
        if (!match && count == 8) {
            int big = h[0] == 0xca && h[1] == 0xfe && h[2] == 0xba && (h[3] == 0xbe || h[3] == 0xbf);
            int little = (h[0] == 0xbe || h[0] == 0xbf) && h[1] == 0xba && h[2] == 0xfe && h[3] == 0xca;
            uint32_t arches = big ? ((uint32_t)h[4]<<24 | (uint32_t)h[5]<<16 | (uint32_t)h[6]<<8 | h[7]) :
                ((uint32_t)h[7]<<24 | (uint32_t)h[6]<<16 | (uint32_t)h[5]<<8 | h[4]);
            match = (big || little) && arches >= 1 && arches <= 32;
        }
        if (match && fwrite(path, 1, (size_t)n, stdout) != (size_t)n) { free(path); return 1; }
    }
    int failed = ferror(stdin) || fflush(stdout);
    free(path);
    return failed ? 1 : 0;
}
