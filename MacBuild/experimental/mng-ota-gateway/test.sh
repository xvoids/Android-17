set -eu
d=$(mktemp -d ./test.XXXXXXXX)
trap 'rm -r "$d"' EXIT
p=/opt/homebrew/opt/openssl@3
mkdir -m700 "$d/state" "$d/trust"
cp "$1" "$d/trust/firmware"
clang -DMNG_HOST_TEST -DROOT="\"$d/state\"" -DTRUST="\"$d/trust\"" -I"$p/include" -L"$p/lib" manager.c -lcrypto -o "$d/manager"
cp "$2" "$d/bad"
printf x >>"$d/bad"
"$d/manager" stage-ota "$d/bad" "$3" && exit 1 || test $? = 65
test ! -e "$d/state/ota-inbox"
"$d/manager" stage-ota "$2" "$3"
cmp "$2" "$d/state/ota-inbox/pending.zip"
cmp "$3" "$d/state/ota-inbox/pending.zip.sig"
"$d/manager" stage-ota "$2" "$3" && exit 1 || test $? = 75
if [ "$#" -ge 5 ]; then
 dir="$d/state/ota-inbox"
 cp "$4" "$dir/pending.zip"
 cp "$5" "$dir/pending.zip.sig"
 stage() { "$d/manager" stage-ota "$2" "$3"; }
 stage "$@" && exit 1 || test $? = 75
 cmp "$4" "$dir/pending.zip"
 printf 'mng-ota-1\n' >"$d/state/marker"
 printf x >>"$dir/pending.zip.sig"
 stage "$@" && exit 1 || test $? = 75
 cmp "$4" "$dir/pending.zip"
 cp "$5" "$dir/pending.zip.sig"
 stage "$@"
 cmp "$4" "$dir/completed-1.zip"
 cmp "$5" "$dir/completed-1.zip.sig"
 cmp "$2" "$dir/pending.zip"
 cmp "$3" "$dir/pending.zip.sig"
 stage "$@" && exit 1 || test $? = 75
 echo "PASS: confirmed prior release archived, unknown state and replay refused"
fi
{
echo 'import java.io.*; import java.security.*; import java.nio.charset.StandardCharsets; import java.util.Arrays;
class Trial { static final int MAGIC=0x4d4e4732,INSTALL=2,LIMIT=33554432;'
sed -n '/private static byte\[\] download/,/private void updateFirmware/{ /private void updateFirmware/!p; }' K518ManagerGateway.java
cat <<'JAVA'
public static void main(String[] args) throws Exception {
 if(!args[1].isEmpty()) {
   java.nio.file.Path b=java.nio.file.Path.of(args[1]);
   byte[] key=java.nio.file.Files.readAllBytes(java.nio.file.Path.of(args[0]));
   checkBridge(b,key);
   try {checkBridge(b.resolveSibling("missing.zip"),key);throw new Error();} catch(IOException ok){}
   System.out.println("PASS: pinned bridge and signature, missing bridge rejected");
 }
 String base=releaseBase("mng-ota-1"); byte[] pin=java.nio.file.Files.readAllBytes(java.nio.file.Path.of(args[0]));
 byte[] meta=download(base+"/manifest",512),auth=download(base+"/manifest.sig",256);
 validate(meta,auth,pin,"mng-ota-1",null); byte[] pkg=download(base+"/update.zip",LIMIT);
 validate(meta,auth,pin,"mng-ota-1",pkg); Signature verifier=Signature.getInstance("SHA256withRSA");
 verifier.initVerify(KeyFactory.getInstance("RSA").generatePublic(new java.security.spec.X509EncodedKeySpec(pin)));
 verifier.update(pkg); if(!verifier.verify(download(base+"/update.zip.sig",256)))throw new Error();
 System.out.println("GitHub OTA verified bytes="+pkg.length);
 KeyPairGenerator gen=KeyPairGenerator.getInstance("RSA"); gen.initialize(2048);
 KeyPair k=gen.generateKeyPair(); byte[] der=k.getPublic().getEncoded();
 byte[] z=new byte[1024],s=new byte[256];
 String hash=String.format("%064x",new java.math.BigInteger(1,MessageDigest.getInstance("SHA-256").digest(z)));
 byte[] m=("K518-TEST-17\nmng-ota-1\n2\n"+hash+"\n").getBytes(StandardCharsets.US_ASCII);
 Signature v=Signature.getInstance("SHA256withRSA");v.initSign(k.getPrivate());v.update(m);byte[] a=v.sign();
 validate(m,a,der,"mng-ota-1",z);
 try {validate(m,a,der,"mng-ota-2",z);throw new Error();} catch(IOException ok){}
 z[0]=1;try {validate(m,a,der,"mng-ota-1",z);throw new Error();} catch(IOException ok){}
 m[0]=0;try {validate(m,a,der,"mng-ota-1",null);throw new Error();} catch(IOException ok){}
 try {download("http://localhost",512);throw new Error();} catch(IOException ok){}
 ByteArrayOutputStream b=new ByteArrayOutputStream();
 byte[] r=new byte[20];System.arraycopy("MNG2".getBytes(),0,r,0,4);
 deliver(new DataOutputStream(b),new DataInputStream(new ByteArrayInputStream(r)),z,s);
 if(b.size()!=1328 || !new String(b.toByteArray(),16,8).equals("firmware"))throw new Error();
 r[7]=75;try {deliver(new DataOutputStream(b),new DataInputStream(new ByteArrayInputStream(r)),z,s);throw new Error();}catch(IOException ok){}
 System.out.println("PASS: staging pair, invalid signature, duplicate, manifest, version, digest, HTTPS requirement, request framing, refusal");
}}
JAVA
} >"$d/Trial.java"
java "$d/Trial.java" "$1" "${6:-}"
