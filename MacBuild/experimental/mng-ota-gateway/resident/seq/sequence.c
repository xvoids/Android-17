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
