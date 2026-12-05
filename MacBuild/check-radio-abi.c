#define _POSIX_C_SOURCE 200809L
#ifdef __APPLE__
#define _DARWIN_C_SOURCE
#endif
#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

struct symbol { char *name; uint32_t crc; };
struct list { struct symbol *v; size_t n; };
static int add(struct list *list, const char *name, const char *value) {
    char *end = NULL; errno = 0;
    unsigned long n = strtoul(value, &end, 16);
    if (errno || end == value || *end || n > UINT32_MAX || !*name) return 0;
    struct symbol *p = realloc(list->v, (list->n + 1) * sizeof(*p));
    if (!p) return 0;
    list->v = p; p[list->n].name = strdup(name);
    if (!p[list->n].name) return 0;
    p[list->n++].crc = (uint32_t)n; return 1;
}
static int lookup(const struct list *list, const char *name, uint32_t *crc) {
    for (size_t i = list->n; i > 0; --i) if (!strcmp(list->v[i-1].name, name)) { *crc = list->v[i-1].crc; return 1; }
    return 0;
}
static int load(const char *path, struct list *list, const char *module) {
    FILE *f = fopen(path, "r"); if (!f) return 0;
    char *line = NULL; size_t cap = 0; ssize_t n; int ok = 1; size_t row = 0;
    while ((n = getline(&line, &cap, f)) >= 0) {
        ++row; if (n && line[n-1] == '\n') line[--n] = 0;
        if (module && row == 1) { if (strcmp(line, "module\tsymbol\tcrc32")) ok = 0; continue; }
        char *save = NULL, *a = strtok_r(line, module ? "\t" : " \t", &save);
        char *b = strtok_r(NULL, module ? "\t" : " \t", &save);
        char *c = strtok_r(NULL, module ? "\t" : " \t", &save);
        if (!a || !b || !c) { ok = 0; break; }
        if (module) { if (!strcmp(a, module) && !add(list, b, c)) { ok = 0; break; } }
        else if (!add(list, b, a)) { ok = 0; break; }
    }
    if (ferror(f)) ok = 0;
    free(line); if (fclose(f)) ok = 0; return ok;
}
static void release(struct list *list) { for (size_t i = 0; i < list->n; ++i) free(list->v[i].name); free(list->v); }
int main(int argc, char **argv) {
    if (argc != 6) { fprintf(stderr, "usage: check-radio-abi REFERENCE SYMVERS RADIO_SYMVERS MODULE VERSIONS\n"); return 2; }
    struct list expected = {0}, exports = {0}, imported = {0};
    FILE *f = NULL; int ok = 0, layout = 0;
    if (!load(argv[1], &expected, argv[4]) || !expected.n || !load(argv[2], &exports, NULL) || !load(argv[3], &exports, NULL)) goto done;
    f = fopen(argv[5], "rb"); if (!f) goto done;
    unsigned char record[64]; size_t n;
    while ((n = fread(record, 1, sizeof(record), f)) == sizeof(record)) {
        uint32_t crc = (uint32_t)record[0] | (uint32_t)record[1]<<8 | (uint32_t)record[2]<<16 | (uint32_t)record[3]<<24;
        char name[61]; size_t i = 0;
        while (i < 60 && record[i+4]) { if (record[i+4] > 127) goto done; name[i] = (char)record[i+4]; ++i; }
        name[i] = 0;
        uint32_t expected_crc, export_crc, duplicate;
        if (!*name || lookup(&imported, name, &duplicate) || !lookup(&expected, name, &expected_crc) ||
            !lookup(&exports, name, &export_crc) || crc != expected_crc || crc != export_crc) {
            fprintf(stderr, "Unexpected symbol version in %s: %s (0x%08x)\n", argv[4], name, crc); goto done;
        }
        char hex[9]; snprintf(hex, sizeof(hex), "%08x", crc);
        if (!add(&imported, name, hex)) goto done;
        if (!strcmp(name, "module_layout")) layout = 1;
    }
    if (n || ferror(f) || !layout) goto done;
    printf("%s: %zu verified symbol versions\n", argv[4], imported.n); ok = 1;
done:
    if (f) fclose(f);
    if (!ok) fprintf(stderr, "Radio ABI check failed: %s\n", argv[4]);
    release(&expected); release(&exports); release(&imported); return ok ? 0 : 1;
}
