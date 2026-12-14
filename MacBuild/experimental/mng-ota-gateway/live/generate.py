from pathlib import Path
src=Path('../manager.c').read_text()
a=Path('../../autonomous/manager.c').read_text()
part=a[a.index('static int geometry('):a.index('int main(')]
part=part.replace('&& verify("firmware",data,n,sig,s);','&& ota_matches(data,n,"6bdb85a27ad15e08f8c65f54ff79373061ba7206caa60b7283e42598fdf5cd2d") && verify("firmware",data,n,sig,s);')
part=part.replace('bool signed_ok = verify','bool signed_ok = ota_matches(bytes,package_size,"33cf35c2f1e29fbc03975f7aef45a769af1b4a017c1493ac838a6e1dcf75e35a") && verify')
part+='''
static int ota_install(void) {
    unsigned char *z=NULL,*s=NULL;
    size_t n=0,sn=0;
    int rc=65;
    if(read_file(ROOT "/ota2/incoming.zip",&z,&n,LIMIT) &&
       read_file(ROOT "/ota2/incoming.sig",&s,&sn,SIGNATURE_LIMIT) &&
       ota_matches(z,n,"6bdb85a27ad15e08f8c65f54ff79373061ba7206caa60b7283e42598fdf5cd2d"))
        rc=stage_ota(z,n,s,sn);
    free(z); free(s);
    if(rc) return rc;
    puts("MNG staged signed OTA 2");
    fflush(stdout);
    if(firmware_check(0)) return 74;
    return firmware_check(1);
}
'''
i=src.index('int main(')
src=src[:i]+part+src[i:]
src=src.replace('    umask(0077);\n#ifdef MNG_HOST_TEST','    umask(0077);\n    if(argc==2 && !strcmp(argv[1],"install-ota2")) return ota_install();\n#ifdef MNG_HOST_TEST')
assert 'install-ota2' in src
Path('manager.c').write_text(src)
s=Path('../K518ManagerGateway.java').read_text()
Path('Fetch.java').write_text('''import java.io.*;
import java.security.*;
import java.nio.file.*;
import java.nio.charset.StandardCharsets;
class Fetch {
'''+s[s.index('    private static byte[] download'):s.index('    private static void deliver')]+'''
 public static void main(String[] args) throws Exception {
   Path root=Path.of("/data/android17-mng/ota2");
   byte[] pin=Files.readAllBytes(Path.of("/system_ext/etc/android17-mng/firmware"));
   String marker=Files.readString(Path.of("/system/etc/k518-mng-version")).trim();
   if(!"mng-ota-1".equals(marker)) throw new IOException("wrong base");
   checkBridge(Path.of("/cache/recovery/k518-mng-bridge.zip"),pin);
   String base=releaseBase(marker);
   System.out.println("MNG fetching "+base);
   byte[] m=download(base+"/manifest",512),a=download(base+"/manifest.sig",256);
   validate(m,a,pin,marker,null);
   byte[] z=download(base+"/update.zip",33554432),s=download(base+"/update.zip.sig",256);
   validate(m,a,pin,marker,z);
   Signature v=Signature.getInstance("SHA256withRSA");
   v.initVerify(KeyFactory.getInstance("RSA").generatePublic(new java.security.spec.X509EncodedKeySpec(pin)));
   v.update(z);
   if(!v.verify(s)) throw new IOException("bad signature");
   System.out.println("Manifest, digest and signature verified: "+z.length);
   if(args.length==1 && "check".equals(args[0])) return;
   Files.write(root.resolve("incoming.sig"),s,StandardOpenOption.CREATE_NEW);
   Files.write(root.resolve("incoming.zip"),z,StandardOpenOption.CREATE_NEW);
 }
}
''')
