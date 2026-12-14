// Проверяет подписанный комплект и атомарно выбирает его версию.
// В этом интерфейсе только системный оператор вызывает команды установки.
// Менеджер удерживает блокировку продукта до завершения локальной службы.
#define _GNU_SOURCE
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <grp.h>
#include <inttypes.h>
#include <limits.h>
#include <openssl/crypto.h>
#include <openssl/evp.h>
#include <openssl/x509.h>
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <unistd.h>

#if defined(__ANDROID__) || defined(MNG_LINUX_RUNTIME_TEST)
#include <sys/prctl.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <sys/un.h>
#include <sys/wait.h>
#endif
#if defined(__ANDROID__) || defined(MNG_VENDING_TEST)
#include <sys/sysmacros.h>
#endif
#ifdef __ANDROID__
#include <arpa/inet.h>
#include <elf.h>
#include <netinet/in.h>
#include <poll.h>
#include <sys/system_properties.h>
#include <time.h>
#endif

#ifndef ROOT
#define ROOT "/data/android17-mng"
#endif
#ifndef TRUST
#define TRUST "/system_ext/etc/android17-mng"
#endif
#ifndef CUBE_DATA
#define CUBE_DATA "/data/misc/android17-mng-cube"
#endif
#ifndef LISTENER_RUN
#define LISTENER_RUN "/data/misc/android17-mng-listener/run"
#endif
#define CUBE_PRODUCT "cube-server"
#define CUBE_LOOPBACK UINT32_C(0x7f000001)
#define CUBE_CREDENTIAL_SIZE 129U
#define LISTENER_PRODUCT "tcn-listener"
#define BRIDGE_PRODUCT "uart-pty-bridge"
#define BRIDGE_SERVICE "android17_mng_bridge"
#define OBSERVER_ROOT "/data/local/uart-pty"
#ifndef BRIDGE_GUARDIAN
#define BRIDGE_GUARDIAN "/system_ext/bin/qw1-uart-guardian"
#endif
#ifndef VENDING_UART
#define VENDING_UART "/dev/ttyS1"
#endif
#define LIMIT (32U * 1024U * 1024U)
#define SIGNATURE_LIMIT 4096U
#define HEADER_SIZE 48U
#define RELEASE_MODE 0755
#define CUBE_UID 2950
#define INET_GID 3003

struct selection {
    uint32_t current, previous, highest, trial;
};

enum operation {
    STATUS = 1, INSTALL, ROLLBACK, REMOVE, RUN, CHECK, INSTALL_TRIAL, CONFIRM,
    CONFIGURE_CUBE, ENROLL_CUBE,
};

static const char *path_at(const char *base, const char *leaf, char path[PATH_MAX]) {
    int length = snprintf(path, PATH_MAX, "%s/%s", base, leaf);
    return length > 0 && length < PATH_MAX ? path : NULL;
}

static bool product_valid(const char *id) {
    return id[0] >= 'a' && id[0] <= 'z' && strlen(id) < 32 &&
           id[strspn(id, "abcdefghijklmnopqrstuvwxyz0123456789-")] == '\0';
}

static bool directory_ok(int fd) {
    struct stat status;
    return fstat(fd, &status) == 0 && S_ISDIR(status.st_mode) &&
           status.st_uid == geteuid() && (status.st_mode & 0777) == 0700;
}

static bool read_file(const char *path, unsigned char **bytes, size_t *length, size_t limit) {
    int fd = open(path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK);
    if (fd < 0) return false;
    struct stat status;
    bool ok = fstat(fd, &status) == 0 && S_ISREG(status.st_mode) &&
              status.st_size > 0 && (uintmax_t)status.st_size <= limit;
    *length = ok ? (size_t)status.st_size : 0;
    *bytes = ok ? malloc(*length) : NULL;
    size_t read_size = 0;
    while (*bytes && read_size < *length) {
        ssize_t count = read(fd, *bytes + read_size, *length - read_size);
        if (count < 0 && errno == EINTR) continue;
        if (count <= 0) break;
        read_size += (size_t)count;
    }
    close(fd);
    return *bytes && read_size == *length;
}

static bool verify(const char *product, const unsigned char *data, size_t size,
                   const unsigned char *signature, size_t signature_size) {
    char key_path[PATH_MAX];
    if (!path_at(TRUST, product, key_path)) return false;
    unsigned char *key_data = NULL;
    size_t key_size = 0;
    bool read_ok = read_file(key_path, &key_data, &key_size, SIGNATURE_LIMIT);
    const unsigned char *cursor = key_data;
    EVP_PKEY *key = read_ok ? d2i_PUBKEY(NULL, &cursor, (long)key_size) : NULL;
    EVP_MD_CTX *ctx = EVP_MD_CTX_create();
    bool ok = key && cursor == key_data + key_size && ctx &&
              EVP_DigestVerifyInit(ctx, NULL, EVP_sha256(), NULL, key) == 1 &&
              EVP_DigestVerifyUpdate(ctx, data, size) == 1 &&
              EVP_DigestVerifyFinal(ctx, signature, signature_size) == 1;
    EVP_MD_CTX_destroy(ctx);
    EVP_PKEY_free(key);
    free(key_data);
    return ok;
}

static uint32_t uint32_be(const unsigned char bytes[4]) {
    return (uint32_t)bytes[0] << 24 | (uint32_t)bytes[1] << 16 |
           (uint32_t)bytes[2] << 8 | bytes[3];
}

static bool load_selection(int dir, struct selection *state) {
    int fd = openat(dir, "selection", O_RDONLY | O_CLOEXEC | O_NOFOLLOW);
    if (fd < 0) return errno == ENOENT;
    state->trial = 0;
    ssize_t count = read(fd, state, sizeof(*state));
    unsigned char extra;
    bool ok = (count == sizeof(*state) || count == sizeof(*state) - sizeof(state->trial)) &&
              read(fd, &extra, 1) == 0 && state->highest > 0 &&
              state->current <= state->highest && state->previous < state->highest &&
              (state->trial == 0 || (state->trial == 1 && state->current == state->highest)) &&
              (!state->previous ||
               (state->current == state->highest && state->previous < state->current));
    close(fd);
    return ok;
}

// Отдельное имя для временного ELF позволяет присвоить метку исполнения
// при создании файла. Метка остаётся с ELF после rename и не попадает в selection.
static bool replace(int dir, const char *name, const void *bytes, size_t size, mode_t mode) {
    const char *pending = mode == RELEASE_MODE ? ".release-pending" : ".pending";
    if (unlinkat(dir, pending, 0) && errno != ENOENT) return false;
    int fd = openat(dir, pending, O_CREAT | O_EXCL | O_WRONLY | O_CLOEXEC, mode);
    if (fd < 0) return false;
    const unsigned char *cursor = bytes;
    while (size) {
        ssize_t count = write(fd, cursor, size);
        if (count < 0 && errno == EINTR) continue;
        if (count <= 0) break;
        cursor += count;
        size -= (size_t)count;
    }
    bool written = !size && fchmod(fd, mode) == 0 && fsync(fd) == 0;
    bool closed = close(fd) == 0;
    if (written && closed && renameat(dir, pending, dir, name) == 0) return fsync(dir) == 0;
    unlinkat(dir, pending, 0);
    return false;
}

#ifdef MNG_HOST_TEST
#define OTA_MARKER ROOT "/marker"
#else
#define OTA_MARKER "/system/etc/k518-mng-version"
#endif

static bool ota_matches(const unsigned char *data,size_t size,const char *expected) {
    unsigned char digest[EVP_MAX_MD_SIZE];
    unsigned int n=0;
    char hex[65];
    if (EVP_Digest(data,size,digest,&n,EVP_sha256(),NULL)!=1 || n!=32) return false;
    for (unsigned int i=0;i<n;++i) snprintf(hex+2*i,3,"%02x",digest[i]);
    return !strcmp(hex,expected);
}

static unsigned version(void) {
    unsigned char *p=NULL;
    size_t n=0;
    unsigned v=0;
    if(read_file(OTA_MARKER,&p,&n,18) && n>=10 && !memcmp(p,"mng-ota-",8)
       && p[8]!='0' && p[n-1]=='\n') {
        for(size_t i=8;i<n-1;i++){
            if(p[i]<'0'||p[i]>'9'){v=0;break;}
            v=v*10+p[i]-'0';
        }
    }
    free(p);
    return v;
}
static bool manifest_ok(unsigned v,const unsigned char *m,size_t n,
                        const unsigned char *a,const unsigned char *z,size_t len) {
    char header[64],hex[65];
    int k=snprintf(header,sizeof header,"K518-TEST-17\nmng-ota-%u\n%u\n",v,v+1);
    if(!v || v>=999999999 || n!=(size_t)k+65 || memcmp(m,header,k) ||
       m[n-1]!='\n'|| !verify("firmware",m,n,a,256))return false;
    memcpy(hex,m+k,64);hex[64]=0;
    return strspn(hex,"0123456789abcdef")==64 && ota_matches(z,len,hex);
}
static bool completed_first(int dir,const unsigned char *next,size_t length) {
    unsigned v=version();
    unsigned char *old=NULL,*sig=NULL,*receipt=NULL;
    size_t n=0,s=0,r=0;
    bool ok=next && length && v>=3 &&
        read_file(ROOT "/ota-inbox/pending.zip",&old,&n,LIMIT) &&
        read_file(ROOT "/ota-inbox/pending.zip.sig",&sig,&s,256) && s==256 &&
        verify("firmware",old,n,sig,s);
    if(ok && v==3)ok=ota_matches(old,n,"7070569511a20d48c44fa0c3434babce6d42e93aa644ac27f065db9f22138f81");
    else if(ok)ok=read_file(ROOT "/ota-inbox/current.receipt",&receipt,&r,768)
        && r>256 && manifest_ok(v-1,receipt+256,r-256,receipt,old,n);
    if(ok)ok=replace(dir,"previous.zip.sig",sig,s,0600) &&
             replace(dir,"previous.zip",old,n,0600);
    free(old);free(sig);free(receipt);
    return ok;
}
static int stage_ota(const unsigned char *zip,size_t n,const unsigned char *sig,size_t sn) {
    if (!zip || n<28 || n>LIMIT || !sig || sn!=256 || memcmp(zip,"PK\003\004",4)
        || zip[n-4]!=255 || zip[n-3]!=255 || !verify("firmware",zip,n,sig,sn)) return 65;
    int base=open(ROOT,O_DIRECTORY|O_NOFOLLOW|O_RDONLY|O_CLOEXEC);
    if (base<0) return 74;
    int rc=74;
    if (directory_ok(base) && (!mkdirat(base,"ota-inbox",0700) || errno==EEXIST)) {
        int dir=openat(base,"ota-inbox",O_RDONLY|O_DIRECTORY|O_NOFOLLOW|O_CLOEXEC);
        if (dir>=0) {
            if (directory_ok(dir) && !flock(dir,LOCK_EX|LOCK_NB)) {
                struct stat st;
                int found=fstatat(dir,"pending.zip",&st,AT_SYMLINK_NOFOLLOW);
                if (!found && !completed_first(dir,zip,n)) rc=75;
                else if ((!found || errno==ENOENT) && replace(dir,"pending.zip.sig",sig,sn,0600)
                         && replace(dir,"pending.zip",zip,n,0600) && !fsync(base)) rc=0;
            }
            close(dir);
        }
    }
    close(base);
    return rc;
}

static bool cube_address_allowed(uint32_t address) {
    return address == CUBE_LOOPBACK || address >> 24 == 10 ||
           address >> 20 == 0xac1 || address >> 16 == 0xc0a8 ||
           address >> 16 == 0xa9fe;
}

#if defined(__ANDROID__) || defined(MNG_LINUX_RUNTIME_TEST)
static bool cube_address_at(int dir, uint32_t *address) {
    int fd = openat(dir, "listen-ipv4", O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK);
    if (fd < 0 && errno == ENOENT) {
        *address = CUBE_LOOPBACK;
        return true;
    }
    if (fd < 0) return false;
    struct stat value;
    bool ok = !fstat(fd, &value) && S_ISREG(value.st_mode) && value.st_uid == geteuid() &&
              value.st_nlink == 1 && (value.st_mode & 0777) == 0600 &&
              value.st_size == (off_t)sizeof *address &&
              read(fd, address, sizeof *address) == (ssize_t)sizeof *address &&
              cube_address_allowed(*address);
    close(fd);
    return ok;
}

static bool cube_address(uint32_t *address) {
    int dir = open(ROOT "/" CUBE_PRODUCT, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
    if (dir < 0 && errno == ENOENT) {
        *address = CUBE_LOOPBACK;
        return true;
    }
    if (dir < 0) return false;
    bool ok = directory_ok(dir) && cube_address_at(dir, address);
    close(dir);
    return ok;
}
#endif

static void release_name(char name[32], uint32_t version) {
    snprintf(name, 32, "release-%" PRIu32, version);
}

static bool release_ok(const struct stat *status) {
    mode_t mode = status->st_mode & 07777;
    return S_ISREG(status->st_mode) && status->st_uid == geteuid() &&
           (mode == RELEASE_MODE || mode == 0700) && status->st_nlink == 1;
}

static bool release_matches(int dir, const char *name, const unsigned char *data, size_t size) {
    int fd = openat(dir, name, O_RDONLY | O_CLOEXEC | O_NOFOLLOW | O_NONBLOCK);
    if (fd < 0) return false;
    struct stat status;
    bool ok = fstat(fd, &status) == 0 && release_ok(&status) &&
              (uintmax_t)status.st_size == size;
    unsigned char chunk[4096];
    while (ok && size) {
        ssize_t count = read(fd, chunk, size < sizeof chunk ? size : sizeof chunk);
        if (count < 0 && errno == EINTR) continue;
        if (count <= 0 || memcmp(chunk, data, (size_t)count)) {
            ok = false;
            break;
        }
        data += count;
        size -= (size_t)count;
    }
    close(fd);
    return ok;
}

static uint32_t signed_version(const char *product, const unsigned char *data, size_t size,
                               const unsigned char *signature, size_t signature_size) {
    unsigned char id[32] = {0};
    memcpy(id, product, strlen(product));
    if (size <= HEADER_SIZE || !signature_size ||
        memcmp(data, "K518MNG1", 8) || memcmp(data + 8, id, sizeof id) ||
        memcmp(data + 44, "\0\0\0\0", 4) ||
        !verify(product, data, size, signature, signature_size))
        return 0;
#ifdef __ANDROID__
    Elf32_Ehdr elf;
    if (size - HEADER_SIZE < sizeof elf) return 0;
    memcpy(&elf, data + HEADER_SIZE, sizeof elf);
    if (memcmp(elf.e_ident, ELFMAG, SELFMAG) ||
        elf.e_ident[EI_CLASS] != ELFCLASS32 || elf.e_ident[EI_DATA] != ELFDATA2LSB ||
        elf.e_ident[EI_VERSION] != EV_CURRENT || elf.e_version != EV_CURRENT ||
        elf.e_machine != EM_ARM || elf.e_type != ET_DYN) return 0;
#endif
    return uint32_be(data + 40);
}

static bool admissible(int dir, const unsigned char *data, size_t size, uint32_t version,
                       struct selection state) {
    if (version > state.highest) return true;
    if (!version || version != state.current || version != state.highest) return false;
    char name[32];
    release_name(name, version);
    return release_matches(dir, name, data + HEADER_SIZE, size - HEADER_SIZE);
}

static bool install(int dir, const unsigned char *data, size_t size, uint32_t version,
                    struct selection state, bool trial) {
    if (!admissible(dir, data, size, version, state)) return false;
    if (version == state.current) return fsync(dir) == 0;
    char name[32], discard[32];
    release_name(name, version);
    uint32_t previous = state.trial ? state.previous : state.current;
    uint32_t obsolete = state.trial ? state.current : state.previous;
    release_name(discard, obsolete);
    if (!replace(dir, name, data + HEADER_SIZE, size - HEADER_SIZE, RELEASE_MODE)) return false;
    struct selection next = {version, previous, version, trial};
    if (!replace(dir, "selection", &next, sizeof next, 0600)) return false;
    if (obsolete) unlinkat(dir, discard, 0);
    return true;
}

static bool rollback(int dir, struct selection state) {
    if (!state.previous) return false;
    char previous[32], discard[32];
    release_name(previous, state.previous);
    release_name(discard, state.current);
    struct stat status;
    if (fstatat(dir, previous, &status, AT_SYMLINK_NOFOLLOW) || !S_ISREG(status.st_mode))
        return false;
    struct selection next = {state.previous, 0, state.highest, 0};
    if (!replace(dir, "selection", &next, sizeof next, 0600)) return false;
    unlinkat(dir, discard, 0);
    return true;
}

static bool remove_releases(int dir, struct selection state) {
    if (state.current) {
        // Сначала снять выбор версии и сохранить предел, запрещающий понижение.
        // После обрыва повтор удаления заканчивает очистку начиная с этой записи.
        struct selection removed = {0, 0, state.highest, 0};
        if (!replace(dir, "selection", &removed, sizeof removed, 0600)) return false;
    }
    if (fsync(dir)) return false;
    int scan_fd = openat(dir, ".", O_RDONLY | O_DIRECTORY | O_CLOEXEC);
    if (scan_fd < 0) return false;
    DIR *scan = fdopendir(scan_fd);
    if (!scan) {
        close(scan_fd);
        return false;
    }
    bool ok = true;
    while (ok) {
        errno = 0;
        struct dirent *entry = readdir(scan);
        if (!entry) {
            ok = errno == 0;
            break;
        }
        const char *name = entry->d_name;
        if (!strncmp(name, "release-", 8)) {
            const char *digits = name + 8;
            if (*digits < '1' || *digits > '9' || digits[strspn(digits, "0123456789")])
                continue;
        } else if (strcmp(name, ".pending") && strcmp(name, ".release-pending")) {
            continue;
        }
        ok = unlinkat(dir, name, 0) == 0;
    }
    closedir(scan);
    return ok && fsync(dir) == 0;
}

#if defined(__ANDROID__) || defined(MNG_LINUX_RUNTIME_TEST)
static int exec_cube(int program, char *const args[], int lock) {
    struct stat status;
    if (lstat(CUBE_DATA, &status) || !S_ISDIR(status.st_mode) ||
        (status.st_mode & 07777) != 0700 || status.st_uid != CUBE_UID || status.st_gid != CUBE_UID)
        return 74;
    if (lock >= 0 && fcntl(lock, F_SETFD, 0)) return 74;
    gid_t groups[] = {INET_GID};
    if (setgroups(1, groups) || setgid(CUBE_UID) || setuid(CUBE_UID) ||
        prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0)) return 77;
    if (chdir(CUBE_DATA)) return 74;
    char *env[] = {"PATH=/system/bin", "TMPDIR=.", NULL};
    fexecve(program, args, env);
    return 74;
}

// CUBE запускается с собственной учётной записью из отдельного каталога данных.
static int run_selected(const char *product, int dir, int lock, uint32_t version) {
    char name[32];
    release_name(name, version);
    int program = openat(dir, name, O_RDONLY | O_CLOEXEC | O_NOFOLLOW);
    struct stat status;
    if (program < 0 || fstat(program, &status) || !release_ok(&status) ||
        ((status.st_mode & 07777) != RELEASE_MODE && fchmod(program, RELEASE_MODE)))
        return 74;

    if (!strcmp(product, BRIDGE_PRODUCT)) {
        char selected[PATH_MAX];
        int length = snprintf(selected, sizeof selected, ROOT "/" BRIDGE_PRODUCT "/%s", name);
        if (length <= 0 || (size_t)length >= sizeof selected || fcntl(lock, F_SETFD, 0))
            return 74;
#ifdef __ANDROID__
        char boot[PROP_VALUE_MAX];
        bool after_boot=__system_property_get("sys.boot_completed",boot) && !strcmp(boot,"1");
#else
        bool after_boot=true;
#endif
        char *args[] = {BRIDGE_GUARDIAN, after_boot ? "start-managed" : "boot-managed", OBSERVER_ROOT,
                        selected, after_boot ? "--service-window-no-pending-operation" : NULL, NULL};
        char *env[] = {"PATH=/system/bin", NULL};
        execve(BRIDGE_GUARDIAN, args, env);
        return 74;
    }

    if (!strcmp(product, LISTENER_PRODUCT)) {
        char boot[37] = {0}, observer[sizeof(((struct sockaddr_un *)0)->sun_path)];
        int source = open("/proc/sys/kernel/random/boot_id", O_RDONLY | O_CLOEXEC);
        if (source < 0) return 74;
        ssize_t count = read(source, boot, sizeof boot - 1);
        close(source);
        if (count != 36 || strspn(boot, "0123456789abcdef-") != 36) return 74;
        int length = snprintf(observer, sizeof observer, OBSERVER_ROOT "/boot-%s/observe.sock", boot);
        if (length <= 0 || (size_t)length >= sizeof observer || chdir(LISTENER_RUN)) return 74;
        if (fcntl(lock, F_SETFD, 0) || prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0)) return 77;
        // UPB2 требует root peer. Отдельный домен SELinux ограничивает
        // сборщик пассивным сокетом и собственным архивом.
        char *args[] = {LISTENER_PRODUCT, "serve-managed", observer, LISTENER_RUN, NULL};
        char *env[] = {"PATH=/system/bin", "TMPDIR=.", NULL};
        fexecve(program, args, env);
        return 74;
    }

    uint32_t address;
    if (!cube_address_at(dir, &address)) return 74;
    char endpoint[sizeof "http://255.255.255.255:12345"];
    snprintf(endpoint, sizeof endpoint, "http://%u.%u.%u.%u:12345",
             address >> 24, (address >> 16) & 255U, (address >> 8) & 255U, address & 255U);
    char *args[] = {"cube-server", "--db", CUBE_DATA "/archive.sqlite",
                    "--listen", endpoint, NULL};
    return exec_cube(program, args, lock);
}
#endif

static int operate(enum operation op, const char *product, const unsigned char *bundle, size_t size,
                   uint32_t version, struct selection *state) {
#ifdef MNG_HOST_TEST
    const char *root = getenv("ANDROID17_MNG_TEST_ROOT");
    if (!root || !*root) return 64;
#else
    const char *root = ROOT;
#endif
#ifndef __ANDROID__
    if ((op == INSTALL || op == INSTALL_TRIAL) && mkdir(root, 0700) && errno != EEXIST) return 74;
#endif
    *state = (struct selection){0};
    bool absent_ok = op == STATUS || op == REMOVE || op == RUN || op == CHECK;
    int base = open(root, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
    if (base < 0) return errno == ENOENT && absent_ok ? 0 : 74;
    int result = 74, dir = -1, lock = -1;
    if (!directory_ok(base)) goto done;
    if (op == INSTALL || op == INSTALL_TRIAL || op == CONFIGURE_CUBE) {
        if (mkdirat(base, product, 0700) && errno != EEXIST) goto done;
        if (fsync(base)) goto done;
    }
    dir = openat(base, product, O_RDONLY | O_DIRECTORY | O_CLOEXEC | O_NOFOLLOW);
    if (dir < 0) {
        if (errno == ENOENT && absent_ok) result = 0;
        goto done;
    }
    if (!directory_ok(dir)) goto done;
    // Менеджер подтверждает выбор после запуска. Работающий процесс
    // держит lifecycle.lock, поэтому внешние операции записи исключены.
    if (op != STATUS && op != CHECK && op != CONFIRM) {
        lock = openat(dir, "lifecycle.lock", O_RDONLY | O_CREAT | O_CLOEXEC | O_NOFOLLOW, 0600);
        if (lock < 0) goto done;
        if (flock(lock, LOCK_EX | LOCK_NB)) {
            if (errno == EWOULDBLOCK) result = 75;
            goto done;
        }
    }
    if (!load_selection(dir, state)) goto done;
    switch (op) {
    case STATUS:
        result = 0;
        break;
    case INSTALL:
    case INSTALL_TRIAL:
        result = install(dir, bundle, size, version, *state, op == INSTALL_TRIAL) ? 0 : 65;
        break;
    case ROLLBACK:
        result = rollback(dir, *state) ? 0 : 65;
        break;
    case REMOVE:
        result = remove_releases(dir, *state) ? 0 : 74;
        break;
    case RUN:
#if defined(__ANDROID__) || defined(MNG_LINUX_RUNTIME_TEST)
        result = state->current ? run_selected(product, dir, lock, state->current) : 0;
#endif
        break;
    case CHECK:
        result = admissible(dir, bundle, size, version, *state) ? 0 : 65;
        break;
    case CONFIRM:
        if (state->current != version || !state->trial) break;
        state->trial = 0;
        result = replace(dir, "selection", state, sizeof(*state), 0600) ? 0 : 74;
        break;
    case CONFIGURE_CUBE:
        result = !strcmp(product, CUBE_PRODUCT) && cube_address_allowed(version) &&
                 replace(dir, "listen-ipv4", &version, sizeof version, 0600) ? 0 : 74;
        break;
    case ENROLL_CUBE:
        result = 64;
        break;
    }
    if (result == 0 && op != STATUS && op != RUN && !load_selection(dir, state)) result = 74;
done:
    if (lock >= 0) close(lock);
    if (dir >= 0) close(dir);
    close(base);
    return result;
}

#if defined(__ANDROID__) || defined(MNG_LINUX_RUNTIME_TEST)
static bool receive(int fd, void *target, size_t length) {
    unsigned char *bytes = target;
    while (length) {
        ssize_t count = recv(fd, bytes, length, 0);
        if (count < 0 && errno == EINTR) continue;
        if (count <= 0) return false;
        bytes += count;
        length -= (size_t)count;
    }
    return true;
}

static void write_uint32_be(unsigned char bytes[4], uint32_t value) {
    bytes[0] = value >> 24;
    bytes[1] = value >> 16;
    bytes[2] = value >> 8;
    bytes[3] = value;
}

#if defined(__ANDROID__) || defined(MNG_VENDING_TEST)
static int set_vending_owner(uint32_t owner) {
    if (owner && (owner < 10000 || owner > 19999)) return 65;
    int device = open(VENDING_UART, O_PATH | O_NOFOLLOW | O_CLOEXEC);
    if (device < 0) return 74;
    int result = 74;
    struct stat value;
    if (fstat(device, &value) || !S_ISCHR(value.st_mode)) goto done;
    if (major(value.st_rdev) == 136) {
        result = 75;
        goto done;
    }
    if (major(value.st_rdev) != 4 || minor(value.st_rdev) != 65) goto done;
    // The verified app owns the node. The bridge and guardian use group root
    // and their own SELinux permissions instead of bypassing DAC for UART.
    const mode_t mode = owner ? 0660 : 0600;
    if (value.st_uid != owner || value.st_gid || (value.st_mode & 07777) != mode) {
        char path[40];
        snprintf(path, sizeof path, "/proc/self/fd/%d", device);
        if (fchownat(device, "", (uid_t)owner, 0, AT_EMPTY_PATH)) goto done;
        if (chmod(path, mode)) {
            (void)fchownat(device, "", value.st_uid, value.st_gid, AT_EMPTY_PATH);
            goto done;
        }
        if (fstat(device, &value) || value.st_uid != owner || value.st_gid ||
            (value.st_mode & 07777) != mode) goto done;
    }
    result = 0;
done:
    close(device);
    return result;
}
#endif

static bool bridge_return_direct(void) {
    pid_t pid = fork();
    if (pid < 0) return false;
    if (!pid) {
        char *args[] = {BRIDGE_GUARDIAN, "return-direct", OBSERVER_ROOT,
                        "--service-window-no-pending-operation", NULL};
        char *env[] = {"PATH=/system/bin", NULL};
        execve(BRIDGE_GUARDIAN, args, env);
        _exit(74);
    }
    int status;
    pid_t waited;
    do waited = waitpid(pid, &status, 0); while (waited < 0 && errno == EINTR);
    return waited == pid && WIFEXITED(status) && WEXITSTATUS(status) == 0;
}

#if defined(__ANDROID__)
static bool bridge_service_running(void) {
    char value[PROP_VALUE_MAX];
    return __system_property_get("init.svc." BRIDGE_SERVICE, value) > 0 && !strcmp(value, "running");
}

static bool bridge_owner_live(const unsigned char *receipt, size_t size) {
    char text[1025];
    if (size >= sizeof text) return false;
    memcpy(text, receipt, size);
    text[size] = 0;
    long pid;
    unsigned long long started;
    if (sscanf(text, "{\"guardian_pid\":%ld,\"guardian_start\":%llu,", &pid, &started) != 2 ||
        pid <= 1 || pid > INT_MAX || !started) return false;
    char path[64];
    snprintf(path, sizeof path, "/proc/%ld/stat", pid);
    int source = open(path, O_RDONLY | O_CLOEXEC);
    if (source < 0) return false;
    ssize_t count = read(source, text, sizeof text - 1);
    close(source);
    if (count <= 0) return false;
    text[count] = 0;
    char *end = strrchr(text, ')'), *save;
    if (!end || end[1] != ' ') return false;
    char *field = strtok_r(end + 2, " ", &save);
    if (!field || *field == 'Z') return false;
    for (unsigned index = 3; field && index < 22; ++index)
        field = strtok_r(NULL, " ", &save);
    return field && strtoull(field, NULL, 10) == started;
}

static bool bridge_phase(uint32_t version, const char *phase) {
    if (!version || !bridge_service_running()) return false;
    char boot[37] = {0}, release[56], boot_field[56], phase_field[56];
    int source = open("/proc/sys/kernel/random/boot_id", O_RDONLY | O_CLOEXEC);
    if (source < 0) return false;
    ssize_t count = read(source, boot, sizeof boot - 1);
    close(source);
    if (count != 36 || strspn(boot, "0123456789abcdef-") != 36) return false;
    snprintf(boot_field, sizeof boot_field, "\"boot\":\"%s\"", boot);
    snprintf(release, sizeof release, "\"managed_release\":%" PRIu32 "}", version);
    snprintf(phase_field, sizeof phase_field, "\"phase\":\"%s\"", phase);
    unsigned char *receipt = NULL;
    size_t bytes = 0;
    bool ok = read_file(OBSERVER_ROOT "/guardian.json", &receipt, &bytes, 1024) &&
              memmem(receipt, bytes, boot_field, strlen(boot_field)) &&
              memmem(receipt, bytes, release, strlen(release)) &&
              memmem(receipt, bytes, phase_field, strlen(phase_field)) &&
              bridge_owner_live(receipt, bytes);
    free(receipt);
    return ok && bridge_service_running();
}
static bool bridge_ready(uint32_t version) { return bridge_phase(version,"forwarding"); }

static void prepare_bridge_on_boot(void) {
    char complete[PROP_VALUE_MAX];
    if (__system_property_get("sys.boot_completed",complete) && !strcmp(complete,"1")) return;
    struct selection state;
    if (operate(STATUS,BRIDGE_PRODUCT,NULL,0,0,&state) || !state.current) return;
    if (state.trial) {
        if (!state.previous || operate(ROLLBACK,BRIDGE_PRODUCT,NULL,0,0,&state)) return;
    }

    char boot[37]={0}, path[PATH_MAX];
    int source=open("/proc/sys/kernel/random/boot_id",O_RDONLY|O_CLOEXEC);
    if (source<0) return;
    ssize_t count=read(source,boot,sizeof boot-1);
    close(source);
    if (count!=36 || strspn(boot,"0123456789abcdef-")!=36) return;
    int length=snprintf(path,sizeof path,OBSERVER_ROOT "/boot-%s",boot);
    if (length<=0 || (size_t)length+sizeof "/route.lock">sizeof path || mkdir(path,0700)) return;
    memcpy(path+length,"/route.lock",sizeof "/route.lock");
    int route=open(path,O_WRONLY|O_CREAT|O_EXCL|O_CLOEXEC|O_NOFOLLOW,0600);
    if (route<0) return;

    if (write(route,"P",1)==1 && !__system_property_set("ctl.start",BRIDGE_SERVICE)) {
        const struct timespec delay={0,100000000};
        for (unsigned attempt=0;attempt<55;++attempt) {
            if (bridge_phase(state.current,"waiting_app")) break;
            if (attempt>8 && !bridge_service_running()) break;
            nanosleep(&delay,NULL);
        }
    }
    // The worker takes this same lock around its only mount. Closing the
    // request before replying prevents a late mount after apps may run.
    int locked;
    do locked=flock(route,LOCK_EX); while (locked && errno==EINTR);
    if (locked || (pwrite(route,"C",1,0)!=1 && ftruncate(route,0)))
        fprintf(stderr,"android17-mng: UART boot route could not be sealed\n");
    close(route);
}

static bool start_bridge(uint32_t version) {
    if (bridge_ready(version)) return true;
    if (bridge_service_running() || __system_property_set("ctl.start", BRIDGE_SERVICE)) return false;
    const struct timespec delay = {0, 250000000};
    for (unsigned attempt = 0; attempt < 600; ++attempt) {
        if (bridge_ready(version)) return true;
        if (attempt > 8 && !bridge_service_running()) return false;
        nanosleep(&delay, NULL);
    }
    return false;
}
#elif defined(MNG_BRIDGE_TEST)
extern bool bridge_ready(uint32_t version);
extern bool start_bridge(uint32_t version);
#else
static bool bridge_ready(uint32_t version) { (void)version; return false; }
static bool start_bridge(uint32_t version) { (void)version; return false; }
#endif

static int manage_bridge(enum operation op, bool service_window, const unsigned char *bundle, size_t size,
                         uint32_t version, struct selection *state) {
    int result = operate(op == INSTALL ? CHECK : STATUS, BRIDGE_PRODUCT, bundle, size, version, state);
    if (result || op == STATUS) return result;
    if (!service_window || (op == ROLLBACK && !state->previous)) return 65;
    if (op == REMOVE && !state->current) return 0;
    bool same = op == INSTALL && state->current == version;
    if (same && bridge_ready(version)) goto confirmed;
    // Активный выпуск остаётся выбранным до подтверждения прямого обмена.
    // Повтор пробного запуска первой установки проходит проверки guardian.
    if (state->current && !(same && state->trial && !state->previous) && !bridge_return_direct())
        return 74;
    result = operate(op == INSTALL ? INSTALL_TRIAL : op, BRIDGE_PRODUCT, bundle, size, version, state);
    if (result || op == REMOVE) return result;
    if (!start_bridge(state->current)) return 74;
confirmed:
    return state->trial ? operate(CONFIRM, BRIDGE_PRODUCT, NULL, 0, state->current, state) : 0;
}

#if defined(__ANDROID__) || defined(MNG_LIFECYCLE_TEST)
struct runtime {
    const char *product;
    const char *service;
    bool (*health)(void);
};

#ifdef __ANDROID__
static bool cube_ready(void) {
    uint32_t address;
    if (!cube_address(&address)) return false;
    int fd = socket(AF_INET, SOCK_STREAM | SOCK_CLOEXEC, 0);
    if (fd < 0) return false;
    const struct timeval deadline = {0, 100000};
    const struct sockaddr_in local = {
        .sin_family = AF_INET, .sin_port = htons(12345), .sin_addr.s_addr = htonl(address),
    };
    static const char query[] = "GET /health HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n";
    static const char expected[] = "HTTP/1.1 200 ";
    char response[sizeof expected - 1];
    bool ready = !setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &deadline, sizeof deadline) &&
                 !setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &deadline, sizeof deadline) &&
                 !connect(fd, (const struct sockaddr *)&local, sizeof local) &&
                 send(fd, query, sizeof query - 1, MSG_NOSIGNAL) == (ssize_t)(sizeof query - 1) &&
                 receive(fd, response, sizeof response) &&
                 !memcmp(response, expected, sizeof response);
    close(fd);
    return ready;
}

static bool listener_ready(void) {
    int fd = socket(AF_UNIX, SOCK_SEQPACKET | SOCK_CLOEXEC, 0);
    if (fd < 0) return false;
    const struct sockaddr_un path = {.sun_family = AF_UNIX, .sun_path = LISTENER_RUN "/listener.sock"};
    const struct timeval deadline = {0, 100000};
    struct ucred peer;
    socklen_t length = sizeof peer;
    char expected[48], response[4096];
    bool ok = !setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &deadline, sizeof deadline) &&
              !setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &deadline, sizeof deadline) &&
              !connect(fd, (const struct sockaddr *)&path, sizeof path) &&
              !getsockopt(fd, SOL_SOCKET, SO_PEERCRED, &peer, &length) &&
              length == sizeof peer && peer.uid == 0 && peer.pid > 1 &&
              send(fd, "status", 6, MSG_NOSIGNAL) == 6;
    if (ok) {
        int prefix = snprintf(expected, sizeof expected, "{\"pid\":%d,", peer.pid);
        ssize_t size = recv(fd, response, sizeof response, MSG_TRUNC);
        ok = prefix > 0 && size >= prefix && (size_t)size <= sizeof response &&
             !memcmp(expected, response, (size_t)prefix);
    }
    close(fd);
    return ok;
}

static const struct runtime runtimes[] = {
    {CUBE_PRODUCT, "android17_mng_cube", cube_ready},
    {LISTENER_PRODUCT, "android17_mng_listener", listener_ready},
};

static bool service_state(const struct runtime *profile, const char *state) {
    char name[64], value[PROP_VALUE_MAX];
    snprintf(name, sizeof name, "init.svc.%s", profile->service);
    int size = __system_property_get(name, value);
    return size == 0 ? !strcmp(state, "stopped") : !strcmp(value, state);
}

static bool ready(const struct runtime *profile) {
    return service_state(profile, "running") && profile->health() && service_state(profile, "running");
}

static bool set_running(const struct runtime *profile, bool start) {
    if (!start && service_state(profile, "stopped")) return true;
    if (start && ready(profile)) return true;
    if ((!start || service_state(profile, "stopped")) &&
        __system_property_set(start ? "ctl.start" : "ctl.stop", profile->service))
        return false;
    const struct timespec delay = {0, 100000000};
    for (unsigned attempt = 0; attempt < (start ? 30U : 25U); ++attempt) {
        if (start ? ready(profile) : service_state(profile, "stopped")) return true;
        nanosleep(&delay, NULL);
    }
    return false;
}
#else
extern bool cube_ready(void);
extern bool switch_cube(bool start);
static const struct runtime runtimes[] = {{CUBE_PRODUCT, NULL, cube_ready}};
static bool ready(const struct runtime *profile) { return profile->health(); }
static bool set_running(const struct runtime *profile, bool start) {
    (void)profile;
    return switch_cube(start);
}
#endif

static const struct runtime *runtime_for(const char *product) {
    for (size_t i = 0; i < sizeof runtimes / sizeof runtimes[0]; ++i) {
        if (!strcmp(product, runtimes[i].product)) return &runtimes[i];
    }
    return NULL;
}

static int activate(const struct runtime *profile, struct selection *state) {
    const char *product = profile->product;
    if (!state->current) return 0;
    if (set_running(profile, true)) {
        if (!state->trial) return 0;
        return operate(CONFIRM, product, NULL, 0, state->current, state);
    }
    if (state->trial && state->previous && set_running(profile, false) &&
        !operate(ROLLBACK, product, NULL, 0, 0, state) && set_running(profile, true)) return 76;
    return 74;
}

static int manage(const struct runtime *profile, enum operation op, const unsigned char *bundle, size_t size,
                       uint32_t version, struct selection *state) {
    const char *product = profile->product;
    int result = operate(op == INSTALL ? CHECK : STATUS, product, bundle, size, version, state);
    if (result || op == STATUS) return result;
    struct selection before = *state;
    // Проверка подписи и версии опережает остановку. Повтор того же пакета
    // при здоровой службе возвращает выбор без перезапуска процесса.
    if (op == INSTALL && before.current == version && ready(profile))
        return before.trial ? activate(profile, state) : 0;
    if (op == ROLLBACK && !before.previous) return 65;
    if (!set_running(profile, false)) return 75;
    result = operate(op == INSTALL ? INSTALL_TRIAL : op, product, bundle, size, version, state);
    if (result) {
        struct selection observed;
        if (before.current && !operate(STATUS, product, NULL, 0, 0, &observed) &&
            observed.current == before.current) (void)set_running(profile, true);
        return result;
    }
    return op == REMOVE ? 0 : activate(profile, state);
}

static int configure_cube(const struct runtime *profile, uint32_t address, struct selection *state) {
    uint32_t previous;
    if (!profile || !cube_address_allowed(address) || !cube_address(&previous)) return 65;
    int result = operate(STATUS, CUBE_PRODUCT, NULL, 0, 0, state);
    if (result || previous == address) return result;
    if (state->current && !set_running(profile, false)) return 75;
    result = operate(CONFIGURE_CUBE, CUBE_PRODUCT, NULL, 0, address, state);
    if (!result && (!state->current || set_running(profile, true))) return 0;
    if (state->current && !set_running(profile, false)) return 74;
    if (operate(CONFIGURE_CUBE, CUBE_PRODUCT, NULL, 0, previous, state) ||
        (state->current && !set_running(profile, true))) return 74;
    return 69;
}

static int enroll_cube(const unsigned char credential[CUBE_CREDENTIAL_SIZE], struct selection *state) {
    int result = operate(STATUS, CUBE_PRODUCT, NULL, 0, 0, state);
    if (result || !state->current || state->trial) return result ? result : 65;
    char name[32], path[PATH_MAX];
    release_name(name, state->current);
    if (!path_at(ROOT "/" CUBE_PRODUCT, name, path)) return 74;
    int program = open(path, O_RDONLY | O_CLOEXEC | O_NOFOLLOW);
    struct stat value;
    if (program < 0) return 74;
    int input[2];
    if (fstat(program, &value) || !release_ok(&value) || (value.st_mode & 07777) != RELEASE_MODE ||
        pipe2(input, O_CLOEXEC)) {
        close(program);
        return 74;
    }
    ssize_t written = write(input[1], credential, CUBE_CREDENTIAL_SIZE);
    close(input[1]);
    pid_t child = written == CUBE_CREDENTIAL_SIZE ? fork() : -1;
    if (!child) {
        if (input[0] != STDIN_FILENO) {
            if (dup2(input[0], STDIN_FILENO) < 0) _exit(74);
            close(input[0]);
        } else if (fcntl(input[0], F_SETFD, 0)) _exit(74);
        char *args[] = {CUBE_PRODUCT, "--db", CUBE_DATA "/archive.sqlite", "--enroll-terminal", NULL};
        _exit(exec_cube(program, args, -1));
    }
    close(input[0]);
    close(program);
    if (child < 0) return 74;
    int status;
    pid_t waited;
    do waited = waitpid(child, &status, 0); while (waited < 0 && errno == EINTR);
    if (waited != child || !WIFEXITED(status)) return 74;
    int code = WEXITSTATUS(status);
    return code == 0 ? 0 : code == 1 ? 65 : 74;
}
#endif

// system_server проверяет установленный APK. Сокет принимает только его UID;
// SELinux дополнительно связывает подключение с доменом system_server.
// Продукт определён шлюзом по UID, сертификату и профилю прошивки.
static void request(int fd) {
    struct ucred peer;
    socklen_t length = sizeof(peer);
    if (getsockopt(fd, SOL_SOCKET, SO_PEERCRED, &peer, &length) ||
        length != sizeof(peer) || peer.uid != 1000)
        return;
    const struct timeval deadline = {8, 0};
    if (setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &deadline, sizeof deadline) ||
        setsockopt(fd, SOL_SOCKET, SO_SNDTIMEO, &deadline, sizeof deadline))
        return;

    unsigned char header[48];
    if (!receive(fd, header, sizeof header)) return;
#if defined(__ANDROID__) || defined(MNG_VENDING_TEST)
    if (!memcmp(header, "MNGU", 4)) {
        const unsigned char reserved[39] = {0};
        if (header[8]>1 || memcmp(header + 9, reserved, sizeof reserved)) return;
        uint32_t owner=uint32_be(header + 4);
        int result = set_vending_owner(owner);
#ifdef __ANDROID__
        if (!result && owner && header[8]) prepare_bridge_on_boot();
#endif
        write_uint32_be(header + 4, (uint32_t)result);
        (void)send(fd, header, 8, MSG_NOSIGNAL);
        return;
    }
#endif
    enum operation op = (enum operation)header[4];
    size_t size = uint32_be(header + 8);
    size_t signature_size = uint32_be(header + 12);
    char product[32];
    memcpy(product, header + 16, sizeof product);
    const char *end = memchr(product, 0, sizeof product);
    const char zeros[32] = {0};
    bool cube = end && !strcmp(product, CUBE_PRODUCT);
    bool configuring = op == CONFIGURE_CUBE && cube;
    bool enrolling = op == ENROLL_CUBE && cube;
    if (memcmp(header, "MNG2", 4) || header[5] > 1 || memcmp(header + 6, zeros, 2) ||
        !end || memcmp(end, zeros, sizeof product - (size_t)(end - product)) ||
        !product_valid(product) ||
        (!configuring && !enrolling && (op < STATUS || op > REMOVE)) ||
        (header[5] && (op == STATUS || strcmp(product, BRIDGE_PRODUCT))) ||
        (op == INSTALL ? size <= HEADER_SIZE || size > LIMIT ||
                         !signature_size || signature_size > SIGNATURE_LIMIT
                       : size != (configuring ? 4U : enrolling ? CUBE_CREDENTIAL_SIZE : 0U) || signature_size))
        return;

    unsigned char signature[SIGNATURE_LIMIT];
    unsigned char *bundle = size ? malloc(size) : NULL;
    if (size && (!bundle || !receive(fd, bundle, size) ||
                 (signature_size && !receive(fd, signature, signature_size)))) {
        if (enrolling && bundle) OPENSSL_cleanse(bundle, size);
        free(bundle);
        return;
    }
    struct selection state = {0};
    int result = 65;
    bool running = false;
#if defined(__ANDROID__) || defined(MNG_LIFECYCLE_TEST)
    const struct runtime *profile = runtime_for(product);
#endif
    if (!strcmp(product,"firmware")) {
        if (op==INSTALL) result=stage_ota(bundle,size,signature,signature_size);
    } else if (enrolling) {
#if defined(__ANDROID__) || defined(MNG_LIFECYCLE_TEST)
        result = enroll_cube(bundle, &state);
        running = state.current && ready(profile);
#endif
        OPENSSL_cleanse(bundle, size);
    } else if (configuring) {
#if defined(__ANDROID__) || defined(MNG_LIFECYCLE_TEST)
        result = configure_cube(profile, uint32_be(bundle), &state);
        running = state.current && ready(profile);
#endif
    } else if (!strcmp(product, BRIDGE_PRODUCT)) {
        uint32_t version = size ? signed_version(product, bundle, size, signature, signature_size) : 0;
        if (op != INSTALL || version) {
            result = manage_bridge(op, header[5] != 0, bundle, size, version, &state);
            running = result == 0 && bridge_ready(state.current);
        }
#if defined(__ANDROID__) || defined(MNG_LIFECYCLE_TEST)
    } else if (profile) {
#else
    } else if (!strcmp(product, CUBE_PRODUCT) || !strcmp(product, LISTENER_PRODUCT)) {
#endif
        uint32_t version = size ? signed_version(product, bundle, size, signature, signature_size) : 0;
        if (op != INSTALL || version) {
#if defined(__ANDROID__) || defined(MNG_LIFECYCLE_TEST)
            result = manage(profile, op, bundle, size, version, &state);
            running = (result == 0 || result == 76) && state.current && ready(profile);
#else
            result = operate(op, product, bundle, size, version, &state);
#endif
        }
    }
    free(bundle);
    memcpy(header, "MNG2", 4);
    write_uint32_be(header + 4, (uint32_t)result);
    write_uint32_be(header + 8, result == 0 || result == 76 ? state.current : 0);
    write_uint32_be(header + 12, result == 0 || result == 76 ? state.previous : 0);
    write_uint32_be(header + 16, running);
    size_t response_size = 20;
    if (cube) {
        uint32_t address = 0;
        (void)cube_address(&address);
        write_uint32_be(header + 20, address);
        response_size += 4;
    }
    const unsigned char *cursor = header;
    size_t left = response_size;
    while (left) {
        ssize_t count = send(fd, cursor, left, MSG_NOSIGNAL);
        if (count < 0 && errno == EINTR) continue;
        if (count <= 0) break;
        cursor += count;
        left -= (size_t)count;
    }
}

#ifdef __ANDROID__
static void restore_selected_services(void) {
    for (size_t i = 0; i < sizeof runtimes / sizeof runtimes[0]; ++i) {
        const struct runtime *profile = &runtimes[i];
        struct selection selected;
        int startup = operate(STATUS, profile->product, NULL, 0, 0, &selected);
        if (!startup) startup = activate(profile, &selected);
        if (startup) fprintf(stderr, "android17-mng: %s startup result %d\n", profile->product, startup);
    }
}
#endif

static int serve(void) {
    const char *arg = getenv("ANDROID_SOCKET_android17_mng_control");
    if (!arg || !*arg || arg[strspn(arg, "0123456789")]) return 74;
    errno = 0;
    long descriptor = strtol(arg, NULL, 10);
    if (errno || descriptor < 3 || descriptor > INT_MAX) return 74;
    int listener = (int)descriptor;
    if (listen(listener, 4)) return 74;
#ifdef __ANDROID__
    bool restored = false;
#endif
    for (;;) {
#ifdef __ANDROID__
        if (!restored) {
            char boot[PROP_VALUE_MAX];
            if (__system_property_get("sys.boot_completed", boot) && !strcmp(boot, "1")) {
                restore_selected_services();
                restored = true;
            } else {
                struct pollfd control = {.fd = listener, .events = POLLIN};
                int pending = poll(&control, 1, 200);
                if (!pending || (pending < 0 && errno == EINTR)) continue;
                if (pending < 0 || !(control.revents & POLLIN)) return 74;
            }
        }
#endif
        int fd = accept4(listener, NULL, NULL, SOCK_CLOEXEC);
        if (fd < 0 && errno == EINTR) continue;
        if (fd < 0) return 74;
        request(fd);
        close(fd);
    }
}
#endif

static int geometry(const char *path, unsigned long expected) {
    FILE *f = fopen(path, "r");
    unsigned long value;
    if (!f) return 0;
    int ok = fscanf(f, "%lu", &value) == 1 && value == expected;
    fclose(f);
    return ok;
}

static int pending(void) {
    unsigned char *data=NULL,*sig=NULL;
    size_t n=0,s=0;
    int ok=read_file(ROOT "/ota-inbox/pending.zip",&data,&n,LIMIT)
        && read_file(ROOT "/ota-inbox/pending.zip.sig",&sig,&s,SIGNATURE_LIMIT)
        && n>=28 && !memcmp(data,"PK\003\004",4)
        && verify("firmware",data,n,sig,s);
    free(data);free(sig);
    return ok;
}
static int restart_verified(void);
static int firmware_check(int apply) {
    static const char package[] = "/system_ext/etc/android17-mng/k518-mng-bridge.zip";
    static const char signature[] = "/system_ext/etc/android17-mng/k518-mng-bridge.zip.sig";
    unsigned char *bytes = NULL, old[2048], msg[2048] = {0}, readback[2048];
    size_t package_size = 0;
    unsigned char *sig = NULL; size_t sig_size = 0;
    struct stat st;
    if (geteuid() || !geometry("/sys/class/block/mmcblk1/size",30535680) ||
        !geometry("/sys/class/block/mmcblk1p3/start",32768) ||
        !geometry("/sys/class/block/mmcblk1p3/size",8192) ||
        !geometry("/sys/class/block/mmcblk1p16/start",2646016)) return 78;
    if (!read_file(package, &bytes, &package_size, LIMIT) ||
        !read_file(signature, &sig, &sig_size, SIGNATURE_LIMIT)) {
        free(bytes); free(sig); return 65;
    }
    bool signed_ok = ota_matches(bytes,package_size,"33cf35c2f1e29fbc03975f7aef45a769af1b4a017c1493ac838a6e1dcf75e35a") && verify("firmware", bytes, package_size, sig, sig_size);
    free(bytes); free(sig);
    if (!signed_ok || !pending()) return 65;
    int fd = open("/dev/block/mmcblk1p3",(apply ? O_RDWR : O_RDONLY)|O_CLOEXEC|O_NOFOLLOW);
    if (fd < 0 || fstat(fd,&st) || !S_ISBLK(st.st_mode) || flock(fd,LOCK_EX|LOCK_NB) ||
        pread(fd,old,sizeof(old),16384)!=sizeof(old)) {perror("misc");return 74;}
    if (memcmp(old,msg,sizeof(old))) return 75;
    puts("K518 package and idle BCB verified");
    if (!apply) {close(fd);return 0;}
    strcpy((char*)msg,"boot-recovery");
    snprintf((char*)msg+64,768,"recovery\n--update_package=/cache/recovery/k518-mng-bridge.zip\n");
    if (pwrite(fd,msg,sizeof(msg),16384)!=sizeof(msg) || fsync(fd) ||
        pread(fd,readback,sizeof(readback),16384)!=sizeof(readback) || memcmp(msg,readback,sizeof(msg))) {
        perror("BCB verification");return 74;
    }
    close(fd);
    puts("BCB verified; starting recovery");
    fflush(stdout);
    sync();
    return restart_verified();
}


#include <sys/socket.h>
#include <sys/un.h>
#include <sys/time.h>
#include <errno.h>
static int restart_verified(void) {
    int fd=socket(AF_UNIX,SOCK_STREAM|SOCK_CLOEXEC,0);
    struct sockaddr_un a={.sun_family=AF_UNIX,.sun_path="/dev/socket/property_service"};
    const char key[]="sys.k518.ota_verified";
    unsigned char msg[128]={0};
    uint32_t cmd=0x20001,k=sizeof(key)-1,v=1,reply=~0U;
    memcpy(msg,&cmd,4); memcpy(msg+4,&k,4); memcpy(msg+8,key,k);
    memcpy(msg+8+k,&v,4);msg[12+k]='1';
    if(fd<0 || connect(fd,(struct sockaddr*)&a,sizeof a) ||
       send(fd,msg,13+k,MSG_NOSIGNAL)!=(ssize_t)(13+k) ||
       recv(fd,&reply,4,MSG_WAITALL)!=4 || reply) return 71;
    close(fd);return 0;
}
static int exact(int fd,void *buf,size_t n) {
    return recv(fd,buf,n,MSG_WAITALL)==(ssize_t)n;
}
static int handle_ota(int fd) {
    struct ucred peer; socklen_t len=sizeof peer;
    struct timeval t={30,0};
    unsigned char h[8],m[512],auth[256],sig[256];
    if(getsockopt(fd,SOL_SOCKET,SO_PEERCRED,&peer,&len)||peer.uid!=2000 ||
       setsockopt(fd,SOL_SOCKET,SO_RCVTIMEO,&t,sizeof t)||!exact(fd,h,8))return 65;
    size_t n=uint32_be(h),z=uint32_be(h+4);
    if(n>sizeof m || n<65 || z<28 || z>LIMIT || !exact(fd,m,n)||!exact(fd,auth,256))return 65;
    unsigned char *zip=malloc(z);
    if(!zip)return 74;
    int rc=65;
    if(exact(fd,zip,z)&&exact(fd,sig,256)&&manifest_ok(version(),m,n,auth,zip,z)
       && verify("firmware",zip,z,sig,256) && !firmware_check(0)) {
       int dir=open(ROOT "/ota-inbox",O_RDONLY|O_DIRECTORY|O_NOFOLLOW|O_CLOEXEC);
       unsigned char receipt[768];
       memcpy(receipt,auth,256);memcpy(receipt+256,m,n);
       if(dir>=0 && directory_ok(dir)){
           rc=stage_ota(zip,z,sig,256);
           if(!rc && !replace(dir,"current.receipt",receipt,n+256,0600))rc=74;
           if(!rc)rc=firmware_check(1);
       }
       if(dir>=0)close(dir);
    }
    free(zip);return rc;
}
static int serve_ota(void) {
    if(version()<3 || version()>=999999999)return 0;
    char *s=getenv("ANDROID_SOCKET_k518_ota");
    if(!s)return 78;
    int sock=atoi(s);if(sock<3||listen(sock,2))return 74;
    int fd=accept(sock,NULL,NULL);if(fd<0)return 74;
    int rc=handle_ota(fd);
    unsigned char reply=(unsigned char)rc;
    (void)send(fd,&reply,1,MSG_NOSIGNAL);
    close(fd);return rc;
}
int main(int argc, char **argv) {
#ifndef MNG_HOST_TEST
    if (geteuid() != 0) return 77;
#endif
    umask(0077);
    if(argc==2 && !strcmp(argv[1],"serve-ota")) return serve_ota();
#ifdef MNG_HOST_TEST
    if(argc==4 && !strcmp(argv[1],"stage-ota")) {
        unsigned char *z=NULL,*s=NULL;
        size_t n=0,sn=0;
        int rc=65;
        if(read_file(argv[2],&z,&n,LIMIT) && read_file(argv[3],&s,&sn,SIGNATURE_LIMIT))
            rc=stage_ota(z,n,s,sn);
        free(z); free(s); return rc;
    }
#endif
    enum operation op = 0;
    if (argc == 5 && !strcmp(argv[1], "install")) op = INSTALL;
    if (argc == 3 && !strcmp(argv[1], "status")) op = STATUS;
    if (argc == 3 && !strcmp(argv[1], "rollback")) op = ROLLBACK;
    if (argc == 3 && !strcmp(argv[1], "remove-releases")) op = REMOVE;
#if defined(__ANDROID__) || defined(MNG_LINUX_RUNTIME_TEST)
    if (argc == 2 && !strcmp(argv[1], "serve")) return serve();
    if (argc == 3 && !strcmp(argv[1], "run") &&
        (!strcmp(argv[2], CUBE_PRODUCT) || !strcmp(argv[2], LISTENER_PRODUCT) ||
         !strcmp(argv[2], BRIDGE_PRODUCT))) op = RUN;
#endif
    if (!op || !product_valid(argv[2])) return 64;
#ifdef __ANDROID__
    // Удаление активного UART из shell не должно обходить guardian.
    if (!strcmp(argv[2], BRIDGE_PRODUCT) && op != STATUS && op != RUN) return 64;
#endif

    unsigned char *bundle = NULL, *signature = NULL;
    size_t size = 0, signature_size = 0;
    int result = 65;
    struct selection state;
    uint32_t version = 0;
    if (op == INSTALL && read_file(argv[3], &bundle, &size, LIMIT) &&
        read_file(argv[4], &signature, &signature_size, SIGNATURE_LIMIT))
        version = signed_version(argv[2], bundle, size, signature, signature_size);
    if (op != INSTALL || version) result = operate(op, argv[2], bundle, size, version, &state);
    free(bundle);
    free(signature);
    if (result == 0 && op == STATUS)
        printf("current=%" PRIu32 " previous=%" PRIu32 "\n", state.current, state.previous);
    return result;
}
