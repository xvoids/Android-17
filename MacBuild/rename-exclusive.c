/* Atomically publish a completed kit without replacing an existing path. */
#include <errno.h>
#include <stdio.h>
#include <string.h>

int main(int argc, char **argv)
{
    if (argc != 3) {
        fprintf(stderr, "usage: %s SOURCE DESTINATION\n", argv[0]);
        return 2;
    }
    if (renamex_np(argv[1], argv[2], RENAME_EXCL) != 0) {
        fprintf(stderr, "Cannot publish %s: %s\n", argv[2], strerror(errno));
        return 1;
    }
    return 0;
}
