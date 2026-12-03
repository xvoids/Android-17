#include <stdio.h>
#include <string.h>
#include <fcntl.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <unistd.h>
#include <sepol/policydb/services.h>

int main(int argc, char **argv) {
    if (argc != 3 || (strcmp(argv[2], "r2") && strcmp(argv[2], "data"))) {
        fputs("usage: check-k518-tablet-memfd POLICY r2|data\n", stderr);
        return 2;
    }
    int readable = strcmp(argv[2], "data") == 0;
    int fd = open(argv[1], O_RDONLY);
    struct stat s;
    if (fd < 0 || fstat(fd, &s) || s.st_size <= 0) return 2;
    void *data = mmap(NULL, s.st_size, PROT_READ, MAP_PRIVATE, fd, 0);
    if (data == MAP_FAILED || sepol_load_policy(data, s.st_size)) return 2;
    const char context[] = "u:r:qw1_tablet:s0";
    sepol_security_id_t domain, fs, object;
    sepol_security_class_t cls;
    unsigned behavior;
    char *label;
    size_t size;
    if (sepol_context_to_sid(context, sizeof context, &domain) ||
        sepol_fs_use("tmpfs", &behavior, &fs) ||
        sepol_string_to_security_class("file", &cls) ||
        sepol_transition_sid(domain, fs, cls, &object) ||
        sepol_sid_to_context(object, &label, &size)) return 2;
    printf("tmpfs behavior=%u new file label=%s\n", behavior, label);
    const char *expected = readable ? "u:object_r:qw1_tablet_tmpfs:s0" : "u:object_r:tmpfs:s0";
    if (behavior != SECURITY_FS_USE_TRANS || strcmp(label, expected)) return 1;
    const char *perms[] = {"getattr", "read", "write", "map", "execute", "execute_no_trans", "entrypoint"};
    for (size_t i = 0; i < sizeof perms / sizeof perms[0]; i++) {
        struct sepol_av_decision dec;
        sepol_access_vector_t perm;
        if (sepol_string_to_av_perm(cls, perms[i], &perm) ||
            sepol_compute_av(domain, object, cls, perm, &dec)) return 2;
        int allowed = (dec.allowed & perm) == perm;
        printf("%s=%d\n", perms[i], allowed);
        if (allowed != (readable && i < 4)) return 1;
    }
    return 0;
}
