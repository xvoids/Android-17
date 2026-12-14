import subprocess,tempfile,pathlib
P=pathlib.Path
with tempfile.TemporaryDirectory(dir='.') as tmp:
 d=P(tmp)
 src=P('manager.c').read_text()
 harness='''#include <openssl/evp.h>
#include <openssl/pem.h>
#include <errno.h>
#include <stdio.h>
#include <stdbool.h>
#include <stdlib.h>
#include <string.h>
#include <assert.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/stat.h>
#define ROOT "."
#define OTA_MARKER "marker"
#define LIMIT 33554432
#define SIGNATURE_LIMIT 4096
#define TRUST "."
#define path_at(a,b,c) (strcpy(c,b)!=NULL)
#define replace(...) true
'''+src[src.index('static bool read_file'):src.index('\n}',src.index('static bool verify('))+2]+src[src.index('static bool ota_matches'):src.index('static int stage_ota')]+r'''
int main(){
 unsigned char *m,*a,*z;size_t n,s,l;
 assert(read_file("manifest",&m,&n,512)&&read_file("manifest.sig",&a,&s,256)&&read_file("update.zip",&z,&l,LIMIT));
 assert(manifest_ok(3,m,n,a,z,l));
 assert(!manifest_ok(4,m,n,a,z,l)&&!manifest_ok(2,m,n,a,z,l));
 a[0]^=1;assert(!manifest_ok(3,m,n,a,z,l));a[0]^=1;
 z[0]^=1;assert(!manifest_ok(3,m,n,a,z,l));z[0]^=1;
 assert(!manifest_ok(3,m,n-1,a,z,l));
 assert(version()==4 && completed_first(0,z,l));
 puts("PASS signature, tampering, replay, skip, truncated manifest, v4 receipt");
}
'''
 (d/'check.c').write_text(harness)
 for f in P('four/delivery').iterdir():(d/f.name).write_bytes(f.read_bytes())
 (d/'marker').write_text('mng-ota-4\n')
 inbox=d/'ota-inbox';inbox.mkdir()
 for t in ('','.sig'):(inbox/('pending.zip'+t)).write_bytes((d/('update.zip'+t)).read_bytes())
 (inbox/'current.receipt').write_bytes((d/'manifest.sig').read_bytes()+(d/'manifest').read_bytes())
 pem=subprocess.check_output(['openssl','x509','-in',P.home()/'.config/k518-ota-test/signing-cert.pem','-noout','-pubkey'])
 (d/'firmware').write_bytes(subprocess.check_output(['openssl','pkey','-pubin','-outform','DER'],input=pem))
 subprocess.run(['cc','-I/opt/homebrew/opt/openssl@3/include','check.c','-L/opt/homebrew/opt/openssl@3/lib','-lcrypto','-o','check'],cwd=d,check=True)
 subprocess.run(['./check'],cwd=d,check=True)
