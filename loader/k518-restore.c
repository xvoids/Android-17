/* macOS / stock Rockchip Loader. Addresses below are Loader sectors (512 B). */
#include <CommonCrypto/CommonDigest.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/wait.h>
#include <unistd.h>

enum { SECTOR = 512, CHUNK = 32768, FACTORY = 6033408, FACTORY_COUNT = 24494080 };
/* The Android system partition extends over the active /data alias.
 * The safe physical range ends at the first sector of Android /data. */
enum { SYSTEM_LBA = 737280, ANDROID_DATA_LBA = 2637824,
       SYSTEM_COUNT = ANDROID_DATA_LBA - SYSTEM_LBA };
static char rk[PATH_MAX];
struct range { const char *file; unsigned start, count; };
static const struct range images[] = {
    {"images/system.img", SYSTEM_LBA, SYSTEM_COUNT},
    {"images/vendor1-prefix.img", 5554176, 458752},
    {"images/resource.img", 32768, 32768},
    {"images/boot.img", 114688, 65536},
};
static char dir[] = "/tmp/k518-restore.XXXXXX";
static char input[PATH_MAX], output[PATH_MAX], info[PATH_MAX];
static unsigned char wanted[CHUNK * SECTOR], got[CHUNK * SECTOR];

static void fail(const char *msg) {
    fprintf(stderr, "STOP: %s\n", msg);
    exit(EXIT_FAILURE);
}
static void cleanup(void) {
    unlink(input); unlink(output); unlink(info); rmdir(dir);
}
static void run(const char *const args[], const char *stdout_file) {
    pid_t p = fork();
    if (p < 0) fail("fork");
    if (p == 0) {
        if (stdout_file) {
            int fd = open(stdout_file, O_WRONLY | O_CREAT | O_TRUNC, 0600);
            if (fd < 0 || dup2(fd, STDOUT_FILENO) < 0) _exit(126);
            close(fd);
        }
        if (args[0] == rk && chdir(dir)) _exit(126);
        execv(args[0], (char *const *)args);
        _exit(127);
    }
    int status;
    while (waitpid(p, &status, 0) < 0) if (errno != EINTR) fail("waitpid");
    if (!WIFEXITED(status) || WEXITSTATUS(status) != 0) fail(args[0]);
}
static void verify_kit(void) {
    const char *args[] = {"/usr/bin/shasum", "-a", "256", "-c", "SHA256SUMS", NULL};
    run(args, NULL);
}
static FILE *open_img(const char *path, size_t bytes) {
    struct stat s;
    if (stat(path,&s) || !S_ISREG(s.st_mode) || (uint64_t)s.st_size != bytes) fail(path);
    FILE *f = fopen(path, "rb");
    if (!f) fail(path);
    return f;
}
static void read_loader(unsigned sector, unsigned count) {
    if (!count || count > CHUNK) fail("invalid read length");
    char lba[16], size[16];
    snprintf(lba,sizeof lba,"%u",sector); snprintf(size,sizeof size,"%u",count);
    unlink(output);
    const char *args[] = {rk, "rl", lba, size, output, NULL};
    run(args, "/dev/null");
    size_t bytes = (size_t)count*SECTOR;
    FILE *f = open_img(output,bytes);
    if (fread(got,1,bytes,f) != bytes) fail("short Loader read");
    fclose(f);
}
static void match(const char *path, unsigned sector, unsigned count) {
    size_t n = (size_t)count*SECTOR;
    read_loader(sector,count);
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    char hex[2 * CC_SHA256_DIGEST_LENGTH + 1];
    CC_SHA256(got, (CC_LONG)n, digest);
    for (size_t i = 0; i < sizeof digest; ++i) snprintf(hex + 2*i, 3, "%02x", digest[i]);
    if (strcmp(hex, path)) fail("TEST reference sector digest mismatch");
}
static void identify(void) {
    const char *ld[] = {rk,"ld",NULL}, *rfi[] = {rk,"rfi",NULL};
    char line[512];
    run(ld,info);
    FILE *f = fopen(info,"r");
    if (!f || !fgets(line,sizeof line,f) || !strstr(line,"Vid=0x2207,Pid=0x320a")
        || !strstr(line,"Loader") || strstr(line,"Maskrom") || fgets(line,sizeof line,f))
        fail("connect only TEST in stock Loader");
    fclose(f);
    run(rfi,info);
    f = fopen(info,"r");
    bool capacity = false;
    if (!f) fail("flash info");
    while (fgets(line,sizeof line,f)) if (strstr(line,"30535680 Sectors")) capacity = true;
    fclose(f);
    if (!capacity) fail("wrong eMMC capacity");
    match("931ad541186496dd331ab2d6c76eb4fbb03065ac3187e2834f570f08b2cb0fff",8192,8192);
    match("d9bfc081a9353ac2748b29b6535ec91787684d53b92ad955ac4d1c0feb19e28a",0,8192);
    match("f06c10d28f0aaac69105494a1a322cf08cc7bd45510318fb329285e571556e75",FACTORY,128);
    match("d3dff7ef6b40ae7058bee7c525d2e417be21cacd5e8ba0453d54e5be1ea55834",FACTORY+FACTORY_COUNT-128,128);
    puts("OK: stock Loader, capacity, layout and TEST reference sectors");
}
static void protect_digest(unsigned char hash[CC_SHA256_DIGEST_LENGTH]) {
    CC_SHA256_CTX ctx;
    CC_SHA256_Init(&ctx);
    for (unsigned off=0; off<FACTORY_COUNT;) {
        unsigned n=FACTORY_COUNT-off;
        if (n>CHUNK) n=CHUNK;
        read_loader(FACTORY+off,n);
        CC_SHA256_Update(&ctx,got,n*SECTOR);
        off+=n;
    }
    CC_SHA256_Final(hash,&ctx);
    for (size_t i=0;i<CC_SHA256_DIGEST_LENGTH;i++) printf("%02x",hash[i]);
    puts("  factory userdata"); fflush(stdout);
}
static void process_image(const struct range *r, bool restore) {
    if (r->start >= FACTORY || r->count > FACTORY-r->start) fail("invalid extent");
    FILE *f = open_img(r->file,(size_t)r->count*SECTOR);
    for (unsigned off=0; off<r->count;) {
        unsigned n=r->count-off;
        if (n>CHUNK) n=CHUNK;
        unsigned lba=r->start+off;
        size_t bytes=(size_t)n*SECTOR;
        if (fread(wanted,1,bytes,f)!=bytes) fail(r->file);
        read_loader(lba,n);
        if (memcmp(wanted,got,bytes)) {
            if (!restore) { fprintf(stderr,"mismatch LBA %u\n",lba); fail(r->file); }
            FILE *t=fopen(input,"wb");
            if (!t || fwrite(wanted,1,bytes,t)!=bytes || fclose(t)) fail(input);
            char addr[16]; snprintf(addr,sizeof addr,"%u",lba);
            const char *wl[]={rk,"wl",addr,input,NULL};
            run(wl,"/dev/null");
            read_loader(lba,n);
            if (memcmp(wanted,got,bytes)) fail("write readback");
        }
        off+=n;
    }
    fclose(f); printf("OK: %s, LBA %u + %u\n",r->file,r->start,r->count); fflush(stdout);
}
static void backup_system(const char *path) {
    int fd = open(path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0600);
    if (fd < 0) fail("create new TEST system backup");
    for (unsigned off=0; off<SYSTEM_COUNT;) {
        unsigned n=SYSTEM_COUNT-off;
        if (n>CHUNK) n=CHUNK;
        read_loader(SYSTEM_LBA+off,n);
        size_t left=(size_t)n*SECTOR;
        const unsigned char *cursor=got;
        while (left) {
            ssize_t count=write(fd,cursor,left);
            if (count<0 && errno==EINTR) continue;
            if (count<=0) fail("write TEST system backup");
            cursor+=count;
            left-=(size_t)count;
        }
        off+=n;
    }
    if (fsync(fd) || close(fd)) fail("sync TEST system backup");
    printf("OK: TEST system range before Android /data, Loader LBA %u + %u\n",SYSTEM_LBA,SYSTEM_COUNT);
}
static void check_system_header(void) {
    static const unsigned char erofs[]={0xe2,0xe1,0xf5,0xe0};
    read_loader(SYSTEM_LBA,8);
    if (memcmp(got+1024,erofs,sizeof erofs)) fail("TEST system EROFS header mismatch");
}
static unsigned system_image_count(const char *path) {
    struct stat value;
    if (lstat(path,&value) || !S_ISREG(value.st_mode) || value.st_size<=0 ||
        value.st_size % SECTOR || (uint64_t)value.st_size / SECTOR > SYSTEM_COUNT)
        fail("TEST system image exceeds the range before Android /data or is invalid");
    return (unsigned)((uint64_t)value.st_size/SECTOR);
}
static void check_full_system_image(const char *path) {
    static const unsigned char erofs[]={0xe2,0xe1,0xf5,0xe0};
    if (system_image_count(path)!=SYSTEM_COUNT) fail("a complete TEST system image is required");
    FILE *f=open_img(path,(size_t)SYSTEM_COUNT*SECTOR);
    unsigned char magic[sizeof erofs];
    if (fseek(f,1024,SEEK_SET) || fread(magic,1,sizeof magic,f)!=sizeof magic ||
        memcmp(magic,erofs,sizeof erofs)) fail("local system image has no EROFS header");
    fclose(f);
}
static void process_system(const char *path, unsigned count, bool write_image) {
    struct range system={path,SYSTEM_LBA,count};
    process_image(&system,write_image);
}
int main(int argc,char **argv) {
    if (argc<2 || argc>4) fail("usage: ./tools/k518-restore --check | --probe | --compare | --restore-test | --backup-test-system FILE | --compare-test-system FILE | --write-test-system CURRENT TARGET | --recover-test-system BACKUP");
    bool backup=argc==3&&!strcmp(argv[1],"--backup-test-system");
    bool compare_system_only=argc==3&&!strcmp(argv[1],"--compare-test-system");
    bool write_system=argc==4&&!strcmp(argv[1],"--write-test-system");
    bool recover_system=argc==3&&!strcmp(argv[1],"--recover-test-system");
    unsigned system_count=compare_system_only ? system_image_count(argv[2]) : 0;
    if (argc>2 && !backup && !compare_system_only && !write_system && !recover_system)
        fail("unexpected image path");
    if (write_system || recover_system) check_full_system_image(argv[2]);
    if (write_system) check_full_system_image(argv[3]);
    if (argc==2&&!strcmp(argv[1],"--check")) { verify_kit(); return 0; }
    bool restore=!strcmp(argv[1],"--restore-test"), probe=!strcmp(argv[1],"--probe");
    if (!restore && !probe && !backup && !compare_system_only && !write_system &&
        !recover_system && strcmp(argv[1],"--compare")) fail("unknown operation");
    if (restore) verify_kit();
    if (!realpath("./tools/rkdeveloptool",rk)) fail("open the kit directory first");
    if (!mkdtemp(dir)) fail("temporary directory");
    snprintf(input,sizeof input,"%s/input",dir); snprintf(output,sizeof output,"%s/output",dir);
    snprintf(info,sizeof info,"%s/info",dir); atexit(cleanup);
    identify();
    if (probe) return 0;
    if (backup || compare_system_only || write_system) check_system_header();
    if (backup) { backup_system(argv[2]); return 0; }
    if (compare_system_only) { process_system(argv[2],system_count,false); return 0; }
    if (write_system) {
        process_system(argv[2],SYSTEM_COUNT,false);
        process_system(argv[3],SYSTEM_COUNT,true);
        process_system(argv[3],SYSTEM_COUNT,false);
        return 0;
    }
    if (recover_system) {
        process_system(argv[2],SYSTEM_COUNT,true);
        process_system(argv[2],SYSTEM_COUNT,false);
        return 0;
    }
    unsigned char before[CC_SHA256_DIGEST_LENGTH], after[CC_SHA256_DIGEST_LENGTH];
    if (restore) { puts("Reading full protected factory userdata before restore"); protect_digest(before); }
    for (size_t i=0;i<sizeof images/sizeof images[0];++i) process_image(&images[i],restore);
    if (restore) {
        protect_digest(after);
        if (memcmp(before,after,sizeof before)) fail("factory userdata changed");
        puts("OK: complete factory userdata preserved. TEST remains in Loader.");
    }
    return 0;
}
