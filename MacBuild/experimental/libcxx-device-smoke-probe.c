/* Diagnostic only: load a caller-selected C++ runtime, do not install it. */
#include <dlfcn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef char *(*demangle_fn)(const char *, char *, size_t *, int *);

int main(int argc, char **argv) {
    if (argc != 2) return 2;
    void *lib = dlopen(argv[1], RTLD_NOW | RTLD_LOCAL);
    if (!lib) { fprintf(stderr, "dlopen: %s\n", dlerror()); return 1; }
    demangle_fn demangle = (demangle_fn)dlsym(lib, "__cxa_demangle");
    if (!demangle) { fprintf(stderr, "dlsym: %s\n", dlerror()); return 1; }
    int status = -1;
    char *result = demangle("_Z3foov", NULL, NULL, &status);
    int failed = status != 0 || !result || strcmp(result, "foo()") != 0;
    printf("demangle_status=%d result=%s\n", status, result ? result : "(null)");
    free(result);
    if (dlclose(lib)) return 1;
    return failed;
}
