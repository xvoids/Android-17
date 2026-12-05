/* Experimental decoder for the fields apexd_host writes to apex-info-list.xml.
 * It reads a protobuf ApexManifest, not an APEX container. Fail closed on
 * malformed input; this is not yet a replacement for full APEX activation. */
#include <ctype.h>
#include <inttypes.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#define MAX_MANIFEST (16U * 1024U * 1024U)

struct input { const unsigned char *p, *end; };

static int varint(struct input *in, uint64_t *value)
{
    uint64_t out = 0;
    for (unsigned shift = 0; shift < 70; shift += 7) {
        if (in->p == in->end) return 0;
        unsigned char b = *in->p++;
        if (shift == 63 && b > 1) return 0;
        out |= (uint64_t)(b & 127U) << shift;
        if (!(b & 128U)) { *value = out; return 1; }
    }
    return 0;
}

/* Protobuf strings must be valid UTF-8; XML attributes reject controls. */
static int xml_utf8(const unsigned char *p, size_t n)
{
    for (size_t i = 0; i < n;) {
        unsigned c = p[i++];
        if (c < 0x80) {
            if (c < 0x20 && c != 9 && c != 10 && c != 13) return 0;
            continue;
        }
        unsigned count, cp, min;
        if (c >= 0xc2 && c <= 0xdf) { count = 1; cp = c & 31U; min = 0x80; }
        else if (c >= 0xe0 && c <= 0xef) { count = 2; cp = c & 15U; min = 0x800; }
        else if (c >= 0xf0 && c <= 0xf4) { count = 3; cp = c & 7U; min = 0x10000; }
        else return 0;
        if (count > n - i) return 0;
        while (count--) {
            c = p[i++];
            if ((c & 0xc0U) != 0x80U) return 0;
            cp = (cp << 6) | (c & 63U);
        }
        if (cp < min || cp > 0x10ffffU || (cp >= 0xd800U && cp <= 0xdfffU) ||
            cp == 0xfffeU || cp == 0xffffU) return 0;
    }
    return 1;
}

static int read_string(struct input *in, char **out)
{
    uint64_t length;
    if (!varint(in, &length) || length > (uint64_t)(in->end - in->p) ||
        !xml_utf8(in->p, (size_t)length)) return 0;
    char *copy = malloc((size_t)length + 1U);
    if (!copy) return 0;
    memcpy(copy, in->p, (size_t)length);
    copy[length] = '\0';
    in->p += (size_t)length;
    free(*out);
    *out = copy;
    return 1;
}

static int skip(struct input *in, unsigned wire)
{
    uint64_t n;
    switch (wire) {
    case 0: return varint(in, &n);
    case 1: n = 8; break;
    case 2: if (!varint(in, &n)) return 0; break;
    case 5: n = 4; break;
    default: return 0;
    }
    if (n > (uint64_t)(in->end - in->p)) return 0;
    in->p += (size_t)n;
    return 1;
}

static void xml(const char *s)
{
    for (; *s; ++s) {
        switch (*s) {
        case '&': fputs("&amp;", stdout); break;
        case '<': fputs("&lt;", stdout); break;
        case '>': fputs("&gt;", stdout); break;
        case '"': fputs("&quot;", stdout); break;
        case '\'': fputs("&apos;", stdout); break;
        case '\n': fputs("&#10;", stdout); break;
        case '\r': fputs("&#13;", stdout); break;
        case '\t': fputs("&#9;", stdout); break;
        default: putchar((unsigned char)*s);
        }
    }
}

int main(int argc, char **argv)
{
    unsigned char *buf = NULL;
    char *name = NULL, *version_name = NULL;
    FILE *f = NULL;
    int rc = 1;
    uint64_t version = 0, shared = 0;
    int name_only = argc == 3 && !strcmp(argv[1], "--name");
    if (!name_only && argc != 4) {
        fprintf(stderr, "usage: %s MANIFEST PARTITION DEVICE_PATH | --name MANIFEST\n", argv[0]);
        return 2;
    }
    const char *manifest = name_only ? argv[2] : argv[1];
    const char *part = name_only ? "system" : argv[2];
    const char *path = name_only ? "" : argv[3];
    if (strcmp(part, "system") && strcmp(part, "system_ext") &&
        strcmp(part, "product") && strcmp(part, "vendor") && strcmp(part, "odm"))
        goto fail;
    if (!xml_utf8((const unsigned char *)path, strlen(path))) goto fail;
    f = fopen(manifest, "rb");
    if (!f || fseek(f, 0, SEEK_END)) goto fail;
    long length = ftell(f);
    if (length < 0 || (unsigned long)length > MAX_MANIFEST || fseek(f, 0, SEEK_SET)) goto fail;
    buf = malloc((size_t)length + 1U);
    if (!buf || fread(buf, 1, (size_t)length, f) != (size_t)length) goto fail;
    struct input in = { buf, buf + length };
    while (in.p < in.end) {
        uint64_t key, field;
        if (!varint(&in, &key) || !(field = key >> 3) || field > 0x1fffffffU) goto fail;
        unsigned wire = (unsigned)(key & 7U);
        if (field == 1 && wire == 2) { if (!read_string(&in, &name)) goto fail; }
        else if (field == 2 && wire == 0) { if (!varint(&in, &version)) goto fail; }
        else if (field == 5 && wire == 2) { if (!read_string(&in, &version_name)) goto fail; }
        else if (field == 11 && wire == 0) { if (!varint(&in, &shared)) goto fail; }
        else if (!skip(&in, wire)) goto fail;
    }
    if (!name || !*name || !strcmp(name, ".") || !strcmp(name, "..")) goto fail;
    for (const unsigned char *p = (const unsigned char *)name; *p; ++p)
        if (!((*p >= 'A' && *p <= 'Z') || (*p >= 'a' && *p <= 'z') ||
              (*p >= '0' && *p <= '9') || *p == '.' || *p == '_' || *p == '-')) goto fail;
    if (name_only) {
        puts(name);
        if (ferror(stdout)) goto fail;
        rc = 0;
        goto fail;
    }
    int64_t signed_version = version <= INT64_MAX ? (int64_t)version :
        -1 - (int64_t)(UINT64_MAX - version);
    fputs("<apex-info moduleName=\"", stdout); xml(name);
    fputs("\" modulePath=\"", stdout); xml(path);
    fputs("\" partition=\"", stdout);
    for (const unsigned char *p = (const unsigned char *)part; *p; ++p) putchar(toupper(*p));
    fputs("\" preinstalledModulePath=\"", stdout); xml(path);
    printf("\" versionCode=\"%" PRId64 "\" versionName=\"", signed_version);
    xml(version_name ? version_name : "");
    printf("\" isFactory=\"true\" isActive=\"true\" provideSharedApexLibs=\"%s\"/>\n", shared ? "true" : "false");
    if (ferror(stdout)) goto fail;
    rc = 0;
fail:
    if (rc) fprintf(stderr, "Invalid or unreadable APEX manifest, partition, or path\n");
    if (f) fclose(f);
    free(buf); free(name); free(version_name);
    return rc;
}
