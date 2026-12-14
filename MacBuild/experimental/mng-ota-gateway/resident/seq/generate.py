from pathlib import Path
src=Path('../manager.c').read_text()
src=src[:src.index('// Only the proven TEST')]+Path('sequence.c').read_text()+src[src.index('static int stage_ota'):]
i=src.index('    if(n!=sizeof("K518-TEST')
j=src.index('    free(zip);return rc;',i)
src=src[:i]+'''    if(n>sizeof m || n<65 || z<28 || z>LIMIT || !exact(fd,m,n)||!exact(fd,auth,256))return 65;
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
'''+src[j:]
src=src[:src.index('    unsigned char *m=NULL;',src.index('static int serve_ota'))]+'''    if(version()<3 || version()>=999999999)return 0;
'''+src[src.index('    char *s=getenv("ANDROID_SOCKET_k518_ota")'):]
assert 'mng-ota-2' not in src
Path('manager.c').write_text(src)
s=Path('../Fetch.java').read_text().replace('if(!"mng-ota-2".equals(marker))return;', 'if(!marker.matches("mng-ota-[1-9][0-9]{0,8}") || Integer.parseInt(marker.substring(8))>=999999999)return;')
s=s.replace('throw new IOException("OTA HTTP")','throw new IOException("OTA HTTP "+code)').replace('e.getClass().getSimpleName()','e.getClass().getSimpleName()+(e.getMessage()!=null && e.getMessage().matches("OTA HTTP [0-9]{3}") ? " "+e.getMessage() : "")')
Path('Fetch.java').write_text(s)
