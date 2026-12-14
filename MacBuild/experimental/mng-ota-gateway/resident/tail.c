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
    if(n!=sizeof("K518-TEST-17\nmng-ota-2\n3\n")-1+65 || z<28 || z>LIMIT ||
       !exact(fd,m,n)||!exact(fd,auth,256)||!verify("firmware",m,n,auth,256)||
       memcmp(m,"K518-TEST-17\nmng-ota-2\n3\n",n-65)||m[n-1]!='\n')return 65;
    m[n-1]=0;
    unsigned char *zip=malloc(z);
    if(!zip)return 74;
    int rc=65;
    if(exact(fd,zip,z)&&exact(fd,sig,256)&&ota_matches(zip,z,(char*)m+n-65)
       && verify("firmware",zip,z,sig,256) && !firmware_check(0)) {
       rc=stage_ota(zip,z,sig,256);
       if(!rc)rc=firmware_check(1);
    }
    free(zip);return rc;
}
static int serve_ota(void) {
    unsigned char *m=NULL;size_t n=0;
    if(!read_file(OTA_MARKER,&m,&n,32)||n!=10||memcmp(m,"mng-ota-2\n",10))return 0;
    free(m);
    char *s=getenv("ANDROID_SOCKET_k518_ota");
    if(!s)return 78;
    int sock=atoi(s);if(sock<3||listen(sock,2))return 74;
    int fd=accept(sock,NULL,NULL);if(fd<0)return 74;
    int rc=handle_ota(fd);
    unsigned char reply=(unsigned char)rc;
    (void)send(fd,&reply,1,MSG_NOSIGNAL);
    close(fd);return rc;
}
