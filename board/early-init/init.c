#define _GNU_SOURCE
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/fs.h>
#include <limits.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/mount.h>
#include <sys/stat.h>
#include <sys/sysmacros.h>
#include <sys/syscall.h>
#include <sys/types.h>
#include <unistd.h>

struct part { const char *name; unsigned long start, size; };
static const struct part table[] = {
#include "geometry.h"
};
static int logfd=-1;
static void stop(const char *why) {
    int error=errno;
    dprintf(logfd,"<2>K518 stage1 stopped: %s (errno %d)\n",why,error);
    dprintf(2,"K518 stage1 stopped: %s (errno %d)\n",why,error);
    for (;;) pause();
}
/* Keep the existing init service when the board does not bind the IRQ driver. */
static void select_native_touch(void)
{
    int fd = open("/k518-goodix.ko", O_RDONLY | O_CLOEXEC);
    if (fd < 0) return;
    int ret = syscall(SYS_finit_module, fd, "", 0);
    close(fd);
    if (ret < 0) {
        dprintf(logfd, "<4>K518: Goodix IRQ module unavailable, using poll service\n");
        return;
    }
    const char *rc = "/newroot/vendor/etc/init/k518-board.rc";
    const char *bound = "/sys/bus/i2c/drivers/Goodix-TS/4-005d";
    if (access(bound, F_OK) == 0 &&
        mount("/k518-board-irq.rc", rc, NULL, MS_BIND, NULL) == 0) {
        dprintf(logfd, "<5>K518: GT9271 IRQ driver bound, poll service disabled\n");
        return;
    }
    if (syscall(SYS_delete_module, "goodix", O_NONBLOCK) < 0)
        stop("Goodix IRQ fallback unload");
    dprintf(logfd, "<4>K518: using original GT9271 poll service\n");
}
static void fs(const char *source,const char *dest,const char *type,unsigned long flags,const char *opt) {
    if (mount(source,dest,type,flags,opt)) stop(dest);
}
static void directory(const char *path,mode_t mode) {
    if (mkdir(path,mode) && errno!=EEXIST) stop(path);
}
static int contains_string(const char *file,const char *expected) {
    char data[512];
    int fd=open(file,O_RDONLY|O_CLOEXEC);
    if (fd<0) return 0;
    ssize_t n=read(fd,data,sizeof(data)-1);
    close(fd);
    if (n<1) return 0;
    data[n]=0;
    for(ssize_t i=0; i<n; i+=strlen(data+i)+1)
        if(!strcmp(data+i,expected)) return 1;
    return 0;
}
static void field(char *dst,size_t len,const char *device,const char *key) {
    char p[256];
    if (snprintf(p,sizeof(p),"/sys/class/block/%s/%s",device,key)>=(int)sizeof(p)) stop("sysfs name");
    FILE *fp=fopen(p,"r");
    if (!fp || !fgets(dst,len,fp)) stop(p);
    fclose(fp);
    dst[strcspn(dst,"\n")]=0;
}
static unsigned long number(const char *device,const char *key) {
    char buf[80],*end;
    field(buf,sizeof(buf),device,key);
    unsigned long n=strtoul(buf,&end,10);
    if (end==buf || *end) stop(key);
    return n;
}
static void mount_checked(const char *device,const char *target) {
    char dev[64],path[96],extra;
    unsigned major_nr,minor_nr;
    struct stat st;
    field(dev,sizeof(dev),device,"dev");
    if (sscanf(dev,"%u:%u%c",&major_nr,&minor_nr,&extra)!=2) stop("device number");
    snprintf(path,sizeof(path),"/dev/%s",device);
    if (stat(path,&st) || !S_ISBLK(st.st_mode) || st.st_rdev!=makedev(major_nr,minor_nr)) stop(path);
    int fd=open(path,O_RDONLY|O_CLOEXEC), ro=0;
    if(fd<0 || ioctl(fd,BLKROGET,&ro) || !ro) stop("block device writable");
    close(fd);
    if (!strcmp(target,"/newroot")) fs(path,target,"erofs",MS_RDONLY|MS_NODEV,NULL);
    else fs(path,target,"ext4",MS_RDONLY|MS_NODEV,"noload");
}

/* Permanent Android 17 data occupies only the verified tail of system. */
static void mount_test_data(const char *disk, int virt) {
    const unsigned char uuid[] = {0x74,0xf6,0x9f,0xd,0x24,0x84,0x43,0x34,0x88,0xf6,0x7f,0x90,0x68,0x6d,0x9,0x36};
    char node[64], path[96], devnum[48], uevent[128];
    unsigned int maj, min;
    snprintf(node,sizeof(node),"%s%s16",disk,virt?"":"p");
    if (number(node,"start")!=2646016 || number(node,"size")!=2293760 ||
        number(node,"partition")!=16 || number(node,"ro")!=0) stop("data bounds");
    snprintf(uevent,sizeof(uevent),"/sys/class/block/%s/uevent",node);
    FILE *fp=fopen(uevent,"r");
    char line[256]; int match=0;
    if (!fp) stop(uevent);
    while(fgets(line,sizeof(line),fp)) if(!strcmp(line,"PARTNAME=k518-a17-data\n")) match=1;
    fclose(fp); if(!match) stop("data partition name");
    field(devnum,sizeof(devnum),node,"dev");
    if(sscanf(devnum,"%u:%u",&maj,&min)!=2) stop("data devnum");
    snprintf(path,sizeof(path),"/dev/%s",node);
    int fd=open(path,O_RDONLY|O_CLOEXEC);
    struct stat st;
    unsigned char sb[256]; int ro=1;
    if(fd<0 || fstat(fd,&st) || !S_ISBLK(st.st_mode) || st.st_rdev!=makedev(maj,min) ||
       ioctl(fd,BLKROGET,&ro) || ro || pread(fd,sb,sizeof(sb),1024)!=sizeof(sb) ||
       sb[56]!=0x53 || sb[57]!=0xef || memcmp(sb+104,uuid,sizeof(uuid)) ||
       memcmp(sb+120,"K518_A17_DATA",14)) stop("unexpected data filesystem");
    close(fd);
    fs(path,"/newroot/data","ext4",MS_NOSUID|MS_NODEV|MS_NOATIME,"errors=remount-ro");
    dprintf(logfd,"<5>K518 permanent /data mounted from %s\n",path);
}
int main(void) {
    fs("devtmpfs","/dev","devtmpfs",MS_NOSUID,NULL);
    logfd=open("/dev/kmsg",O_WRONLY|O_CLOEXEC);
    fs("sysfs","/sys","sysfs",0,NULL);
    const char *dt="/sys/firmware/devicetree/base/compatible";
    int virt=contains_string(dt,"linux,dummy-virt");
    if (!virt && !contains_string(dt,"rockchip,rk3288w") && !contains_string(dt,"tcn,k518")) stop("board type");
    if (!virt && !contains_string("/sys/firmware/devicetree/base/dsi@ff960000/panel/compatible","tcn,k518-jd9365da")) stop("unexpected board DTB");
    char disk[48]={0};
    for (int n=0;n<200 && !*disk;n++) {
        DIR *dir=opendir("/sys/class/block");
        if (!dir) stop("block sysfs");
        struct dirent *e;
        while ((e=readdir(dir))) {
            const char *s=e->d_name;
            if (strlen(s)>20 || (virt ? strcmp(s,"vda") : strncmp(s,"mmcblk",6))) continue;
            char path[128],real[PATH_MAX];
            snprintf(path,sizeof(path),"/sys/class/block/%.20s",s);
            if (!realpath(path,real) || (!virt && !strstr(real,"/ff0f0000.dwmmc/"))) continue;
            if (number(s,"size")==30535680 && number(s,"ro")==1) {
                snprintf(disk,sizeof(disk),"%.20s",s);
                break;
            }
        }
        closedir(dir);
        if (!*disk) usleep(50000);
    }
    if (!*disk) stop("protected eMMC not found");
    char system_node[64]={0},vendor_node[64]={0};
    for (unsigned i=0;i<sizeof(table)/sizeof(table[0]);i++) {
        char node[64],key[128],line[256],path[160];
        snprintf(node,sizeof(node),"%s%s%u",disk,virt?"":"p",i+1);
        if(number(node,"partition")!=i+1 || number(node,"start")!=table[i].start ||
           number(node,"size")!=table[i].size || number(node,"ro")!=1) stop(node);
        snprintf(path,sizeof(path),"/sys/class/block/%s/uevent",node);
        snprintf(key,sizeof(key),"PARTNAME=%s\n",table[i].name);
        FILE *fp=fopen(path,"r");
        if (!fp) stop(path);
        int matched=0;
        while(fgets(line,sizeof(line),fp)) if (!strcmp(line,key)) matched=1;
        fclose(fp);
        if (!matched) stop("partition name mismatch");
        if (!strcmp(table[i].name,"system")) strcpy(system_node,node);
        if (!strcmp(table[i].name,"vendor1")) strcpy(vendor_node,node);
    }
    if (virt) {
        int fd=open("/dev/vda", O_RDONLY|O_CLOEXEC), clear=0;
        if (fd<0 || ioctl(fd, BLKROSET, &clear)!=-1 || errno!=EROFS)
            stop("virtual disk can lose its read-only flag");
        close(fd);
        dprintf(2,"K518 QEMU BLKROSET clear refused with EROFS\n");
    }
    directory("/newroot",0755);
    mount_checked(system_node,"/newroot");
    mount_checked(vendor_node,"/newroot/vendor");
    // Android labels nodes and property files on tmpfs. Keep the original
    // devtmpfs available to stage one until the volatile data mount is ready.
    fs("tmpfs","/newroot/dev","tmpfs",MS_NOSUID,"mode=0755");
    const char *nodes[]={"null","zero","full","random","urandom","kmsg","tty","console","ptmx","loop-control"};
    for (unsigned i=0;i<sizeof(nodes)/sizeof(nodes[0]);i++) {
        char source[64], destination[96];
        struct stat st;
        snprintf(source,sizeof(source),"/dev/%s",nodes[i]);
        snprintf(destination,sizeof(destination),"/newroot/dev/%s",nodes[i]);
        if (stat(source,&st) || !S_ISCHR(st.st_mode) || mknod(destination,st.st_mode,st.st_rdev))
            stop(source);
        if (chmod(destination,st.st_mode & 0777)) stop(destination);
    }
    directory("/newroot/dev/block",0755);
    FILE *dm=fopen("/sys/class/misc/device-mapper/dev","r");
    unsigned dm_major,dm_minor;
    if (!dm || fscanf(dm,"%u:%u",&dm_major,&dm_minor)!=2) stop("device-mapper sysfs");
    fclose(dm);
    if (mknod("/newroot/dev/device-mapper",S_IFCHR|0600,makedev(dm_major,dm_minor)))
        stop("device-mapper node");
    fs("/sys","/newroot/sys",NULL,MS_BIND,NULL);
    fs("proc","/newroot/proc","proc",0,"hidepid=2,gid=3009");
    fs("selinuxfs","/newroot/sys/fs/selinux","selinuxfs",0,NULL);
    int jit=open("/newroot/proc/sys/net/core/bpf_jit_enable",O_WRONLY|O_CLOEXEC);
    if (jit<0 || write(jit,"1",1)!=1) stop("enable kernel BPF JIT");
    close(jit);
    directory("/newroot/dev/pts",0755); directory("/newroot/dev/socket",0755);
    directory("/newroot/dev/dm-user",0755); directory("/newroot/dev/selinux",0744);
    fs("devpts","/newroot/dev/pts","devpts",0,NULL);
    directory("/newroot/dev/__properties__",0755);
    const char *mounts[]={"/newroot/mnt","/newroot/debug_ramdisk","/newroot/second_stage_resources","/newroot/metadata","/newroot/cache"};
    for(unsigned i=0;i<sizeof(mounts)/sizeof(mounts[0]);i++)
        fs("tmpfs",mounts[i],"tmpfs",MS_NOSUID|MS_NODEV,"mode=0755");
    mount_test_data(disk,virt);
    if (!virt) {
        select_native_touch();
        static const char *const audio_modules[] = {
            "/k518-audio/es8323.ko", "/k518-audio/k518_analog.ko"
        };
        for (size_t i = 0; i < sizeof audio_modules / sizeof audio_modules[0]; i++) {
            int fd = open(audio_modules[i], O_RDONLY | O_CLOEXEC);
            if (fd < 0 || syscall(SYS_finit_module, fd, "", 0) < 0) {
                dprintf(logfd, "<3>K518: loading %s failed: %m\n", audio_modules[i]);
                if (fd >= 0) close(fd);
                break;
            }
            close(fd);
        }
        static const char *const modules[] = {
            "rtw_core.ko", "rtw_8723x.ko", "rtw_8723d.ko",
            "rtw_sdio.ko", "rtw_8723ds.ko"
        };
        for (size_t i = 0; i < sizeof modules / sizeof modules[0]; i++) {
            char source[96], target[128];
            snprintf(source, sizeof source, "/k518-wifi/%s", modules[i]);
            snprintf(target, sizeof target, "/newroot/system/etc/k518-wifi/%s", modules[i]);
            if (mount(source, target, NULL, MS_BIND, NULL) < 0) {
                dprintf(logfd, "<3>K518: Wi-Fi bind %s failed: %m\n", modules[i]);
                continue;
            }
            if (mount(NULL, target, NULL, MS_REMOUNT | MS_BIND | MS_RDONLY | MS_NODEV | MS_NOSUID | MS_NOEXEC, NULL) < 0)
                dprintf(logfd, "<3>K518: Wi-Fi read-only bind %s failed: %m\n", modules[i]);
        }
        const char *rc="/newroot/system/etc/preloaded-classes";
        fs("/k518-preloaded-classes",rc,NULL,MS_BIND,NULL);
        fs(NULL,rc,NULL,MS_BIND|MS_REMOUNT|MS_RDONLY,NULL);
    }


    directory("/newroot/data/misc",0771);
    directory("/newroot/data/misc/adb",02750);
    int pub=open("/k518_mac.pub",O_RDONLY|O_CLOEXEC);

    char key[2048];ssize_t keylen=pub<0?-1:read(pub,key,sizeof(key));
    int keys=open("/newroot/data/misc/adb/adb_keys",O_WRONLY|O_CREAT|O_EXCL|O_CLOEXEC,0640);
    if(keys<0 && errno!=EEXIST) stop("open initial adb key");
    if(keys>=0) {
        if(keylen<=0 || keylen>=sizeof(key) || write(keys,key,keylen)!=keylen ||
            fchown(keys,1000,2000) || fsync(keys)) stop("save initial adb key");
        close(keys);
    }
    chown("/newroot/data/misc/adb",1000,2000);close(pub);
    directory("/newroot/mnt/vendor",0755); directory("/newroot/mnt/product",0755);
    if (chdir("/newroot") || mount(".","/",NULL,MS_MOVE,NULL) || chroot(".") || chdir("/")) stop("switch root");
    dprintf(2,"K518 stage1: verified 15 read-only partitions; permanent /data; starting Android 17 init\n");
    dprintf(logfd,"<5>K518 stage1: verified 15 read-only partitions; permanent /data; starting Android 17 init\n");
    setenv("PATH","/system/bin:/vendor/bin",1);
    if (virt && fork()==0) {
        sleep(20);
        const char *probe="for i in 1 2 3 4; do echo K518-STATUS api=$(getprop ro.build.version.sdk) adb_auth=$(getprop ro.adb.secure) vndk=$(getprop ro.vndk.version) bpf=$(getprop bpf.progs_loaded) hwsm=$(getprop init.svc.hwservicemanager); sleep 5; done";
        execl("/system/bin/sh","sh","-c",probe,NULL);
        _exit(127);
    }
    execl("/system/bin/init","/system/bin/init","selinux_setup",NULL);
    stop("exec init");
}
