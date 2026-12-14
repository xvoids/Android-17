/* Replace the sole OTA trust key in a K518 TEST recovery image. */
#include <openssl/bn.h>
#include <openssl/evp.h>
#include <openssl/pem.h>
#include <openssl/core_names.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <zlib.h>

enum { PAGE = 16384, PARTITION = 32 * 1024 * 1024, MAX_CPIO = 64 * 1024 * 1024 };
static void require(int ok, const char *why) {
    if (!ok) { fprintf(stderr, "%s\n", why); exit(EXIT_FAILURE); }
}
static size_t align_up(size_t n, size_t unit) { return (n + unit - 1) & ~(unit - 1); }
static uint32_t le(const unsigned char *p) {
    return p[0] | (uint32_t)p[1] << 8 | (uint32_t)p[2] << 16 | (uint32_t)p[3] << 24;
}
static size_t hex(const unsigned char *p) {
    size_t n = 0;
    for (unsigned i = 0; i < 8; ++i) {
        unsigned c = p[i];
        require((c >= '0' && c <= '9') || (c >= 'a' && c <= 'f') ||
                (c >= 'A' && c <= 'F'), "Invalid cpio hex");
        n = n * 16 + (c <= '9' ? c - '0' : (c | 32) - 'a' + 10);
    }
    return n;
}
static void words(FILE *f, const unsigned char buf[256]) {
    for (unsigned i = 0; i < 64; ++i)
        fprintf(f, "%s%lu", i ? "," : "", (unsigned long)le(buf + 4 * i));
}
static char *key_text(const char *path, size_t *len) {
    FILE *f = fopen(path, "r");
    require(f != NULL, "Cannot open certificate");
    X509 *cert = PEM_read_X509(f, NULL, NULL, NULL);
    fclose(f);
    EVP_PKEY *key = cert ? X509_get_pubkey(cert) : NULL;
    BIGNUM *n = NULL, *e = NULL;
    require(key && EVP_PKEY_is_a(key, "RSA") &&
            EVP_PKEY_get_bn_param(key, OSSL_PKEY_PARAM_RSA_N, &n) &&
            EVP_PKEY_get_bn_param(key, OSSL_PKEY_PARAM_RSA_E, &e) &&
            BN_num_bits(n) == 2048 && BN_is_word(e, 65537), "Expected RSA-2048 e=65537");
    BIGNUM *rr = BN_new();
    BN_CTX *ctx = BN_CTX_new();
    unsigned char modulus[256], mont[256];
    require(rr && ctx && BN_set_bit(rr, 4096) && BN_mod(rr, rr, n, ctx) &&
            BN_bn2lebinpad(n, modulus, 256) == 256 &&
            BN_bn2lebinpad(rr, mont, 256) == 256, "Cannot calculate recovery key");
    uint32_t n0 = le(modulus), inverse = 1;
    for (unsigned i = 0; i < 5; ++i) inverse *= 2 - n0 * inverse;
    char *result = NULL;
    f = open_memstream(&result, len);
    require(f != NULL, "Cannot format recovery key");
    fprintf(f, "v4 {64,0x%08x,{", (unsigned)(0u - inverse));
    words(f, modulus);
    fputs("},{", f);
    words(f, mont);
    fputs("}}\n", f);
    require(fclose(f) == 0, "Cannot finish recovery key");
    BN_free(rr); BN_free(n); BN_free(e); BN_CTX_free(ctx);
    EVP_PKEY_free(key); X509_free(cert);
    return result;
}
static size_t replace_key(unsigned char *cpio, size_t used, const char *key, size_t key_len) {
    size_t off = 0, entry = 0, data = 0, next = 0, count = 0, stock_len = 0;
    int trailer = 0;
    while (used - off >= 110) {
        require(!memcmp(cpio + off, "070701", 6), "Expected newc ramdisk");
        size_t names = hex(cpio + off + 94), bytes = hex(cpio + off + 54);
        require(names && names <= used - off - 110, "Invalid cpio name");
        const char *name = (const char *)cpio + off + 110;
        require(memchr(name, 0, names) == name + names - 1, "Invalid cpio name terminator");
        size_t at = align_up(off + 110 + names, 4);
        require(at <= used && bytes <= used - at, "Invalid cpio entry bounds");
        size_t after = align_up(at + bytes, 4);
        require(after <= used, "Invalid cpio padding");
        if (!strcmp(name, "TRAILER!!!")) { trailer = 1; break; }
        if (!strcmp(name, "res/keys")) { ++count; entry = off; data = at; next = after; stock_len = bytes; }
        off = after;
    }
    require(trailer && count == 1, "Expected exactly one recovery key file");
    for (size_t i = align_up(off + 110 + hex(cpio + off + 94), 4); i < used; ++i)
        require(cpio[i] == 0, "Unexpected bytes after cpio trailer");
    while (stock_len && (cpio[data+stock_len-1] == '\n' || cpio[data+stock_len-1] == 0)) --stock_len;
    require(stock_len && cpio[data+stock_len-1] == '}', "Invalid stock recovery key");
    size_t combined = stock_len + 2 + key_len;
    size_t replacement_end = align_up(data + combined, 4);
    require(replacement_end <= MAX_CPIO - (used - next), "Replacement exceeds ramdisk limit");
    memmove(cpio + replacement_end, cpio + next, used - next);
    memcpy(cpio + data + stock_len, ",\n", 2);
    memcpy(cpio + data + stock_len + 2, key, key_len);
    memset(cpio + data + combined, 0, replacement_end - data - combined);
    char size_field[9];
    snprintf(size_field, sizeof(size_field), "%08x", (unsigned)combined);
    memcpy(cpio + entry + 54, size_field, 8);
    return replacement_end + used - next;
}
static void digest(const unsigned char *image, const size_t off[3], unsigned char out[20]) {
    EVP_MD_CTX *ctx = EVP_MD_CTX_new();
    require(ctx && EVP_DigestInit_ex(ctx, EVP_sha1(), NULL), "Cannot start image digest");
    for (unsigned i = 0; i < 3; ++i) {
        const unsigned char *size = image + 8 + 8 * i;
        require(EVP_DigestUpdate(ctx, image + off[i], le(size)) &&
                EVP_DigestUpdate(ctx, size, 4), "Cannot hash image sections");
    }
    require(EVP_DigestUpdate(ctx, image + 32, 544) &&
            EVP_DigestFinal_ex(ctx, out, NULL), "Cannot finish image digest");
    EVP_MD_CTX_free(ctx);
}
int main(int argc, char **argv) {
    require(argc == 4, "usage: pack-test-recovery STOCK_IMAGE OTA_CERT OUTPUT");
    unsigned char *image = malloc(PARTITION), *cpio = malloc(MAX_CPIO);
    require(image && cpio, "Cannot allocate image buffers");
    FILE *f = fopen(argv[1], "rb");
    require(f && fread(image, 1, PARTITION, f) == PARTITION && fgetc(f) == EOF &&
            !ferror(f) && !fclose(f), "Expected a complete 32 MiB recovery partition");
    require(!memcmp(image, "ANDROID!", 8) && le(image + 36) == PAGE &&
            le(image + 8) == 0x7e65a0 && le(image + 16) == 0x5f2098 &&
            le(image + 24) == 0x43600, "Unexpected K518 TEST recovery format");
    const size_t off[3] = { PAGE, PAGE + align_up(le(image + 8), PAGE),
        PAGE + align_up(le(image + 8), PAGE) + align_up(le(image + 16), PAGE) };
    unsigned char sha[20];
    digest(image, off, sha);
    require(!memcmp(sha, image + 576, sizeof(sha)), "Invalid stock recovery digest");

    z_stream z = {0};
    require(inflateInit2(&z, 15 + 16) == Z_OK, "Cannot initialize gzip reader");
    z.next_in = image + off[1]; z.avail_in = le(image + 16);
    z.next_out = cpio; z.avail_out = MAX_CPIO;
    require(inflate(&z, Z_FINISH) == Z_STREAM_END, "Invalid gzip ramdisk");
    for (unsigned i = 0; i < z.avail_in; ++i)
        require(z.next_in[i] == 0, "Unexpected bytes after gzip ramdisk");
    size_t used = z.total_out;
    inflateEnd(&z);
    size_t key_len = 0;
    char *key = key_text(argv[2], &key_len);
    used = replace_key(cpio, used, key, key_len);

    memset(&z, 0, sizeof(z));
    require(deflateInit2(&z, 9, Z_DEFLATED, 15 + 16, 8, Z_DEFAULT_STRATEGY) == Z_OK,
            "Cannot initialize gzip writer");
    z.next_in = cpio; z.avail_in = (unsigned)used;
    z.next_out = image + off[1]; z.avail_out = (unsigned)(off[2] - off[1]);
    require(deflate(&z, Z_FINISH) == Z_STREAM_END, "Ramdisk would move stock sections");
    memset(image + off[1] + z.total_out, 0, z.avail_out);
    require(align_up(z.total_out, PAGE) == off[2] - off[1],
            "Ramdisk would shift the stock second section");
    require(z.total_out <= le(image + 16), "Ramdisk compressed size exceeds stock size");
    deflateEnd(&z);
    digest(image, off, sha);
    memcpy(image + 576, sha, sizeof(sha));
    f = fopen(argv[3], "wbx");
    require(f && fwrite(image, 1, PARTITION, f) == PARTITION && !fclose(f),
            "Cannot write new recovery image");
    free(image); free(cpio); free(key);
    return 0;
}
