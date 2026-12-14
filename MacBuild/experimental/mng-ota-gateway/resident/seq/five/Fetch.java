import java.io.*;
import java.security.*;
import java.nio.file.*;
import java.nio.charset.StandardCharsets;
class Fetch {
    private static byte[] download(String url, int limit) throws IOException {
        return fetch(url,limit,false);
    }
    private static String releaseBase(String marker) throws IOException {
        if(!marker.matches("mng-ota-[1-9][0-9]{0,8}")) throw new IOException("OTA marker");
        int v=Integer.parseInt(marker.substring(8));
        return "https://github.com/xvoids/Android-17/releases/download/k518-test-ota-"+v+"-to-"+(v+1);
    }
    private static byte[] fetch(String url,int limit,boolean redirected) throws IOException {
        java.net.URL u = java.net.URI.create(url).toURL();
        if (!"https".equals(u.getProtocol()) || u.getUserInfo()!=null || u.getHost().isEmpty()
                || u.getRef()!=null || u.getPort()!=-1
                || (redirected ? !"release-assets.githubusercontent.com".equals(u.getHost())
                : !"github.com".equals(u.getHost()) || u.getQuery()!=null
                || !u.getPath().matches("/xvoids/Android-17/releases/download/k518-test-ota-[0-9]+-to-[0-9]+/(manifest|update[.]zip)([.]sig)?"))) throw new IOException("OTA endpoint");
        javax.net.ssl.HttpsURLConnection c=(javax.net.ssl.HttpsURLConnection)u.openConnection();
        c.setInstanceFollowRedirects(false);
        c.setUseCaches(false);
        c.setConnectTimeout(15000);
        c.setReadTimeout(30000);
        try {
            int code=c.getResponseCode();
            if(!redirected && (code==302 || code==307)) {
                String location=c.getHeaderField("Location");
                if(location==null) throw new IOException("Missing asset");
                return fetch(location,limit,true);
            }
            if(code!=200 || c.getContentLengthLong()>limit) throw new IOException("OTA HTTP "+code);
            try(InputStream in=c.getInputStream()) {
                java.io.ByteArrayOutputStream data=new java.io.ByteArrayOutputStream();
                byte[] buf=new byte[32768];
                for(int n;(n=in.read(buf))!=-1;) {
                    if(n>limit-data.size()) throw new IOException("OTA oversize");
                    data.write(buf,0,n);
                }
                return data.toByteArray();
            }
        } finally { c.disconnect(); }
    }

    private static void validate(byte[] manifest,byte[] sig,byte[] der,String current,byte[] zip)
            throws java.security.GeneralSecurityException,IOException {
        java.security.Signature verifier=java.security.Signature.getInstance("SHA256withRSA");
        verifier.initVerify(java.security.KeyFactory.getInstance("RSA").generatePublic(
                new java.security.spec.X509EncodedKeySpec(der)));
        verifier.update(manifest);
        if(!verifier.verify(sig)) throw new IOException("OTA manifest signature");
        String[] f=new String(manifest,StandardCharsets.US_ASCII).split("\n",-1);
        if(f.length!=5 || !f[4].isEmpty() || !"K518-TEST-17".equals(f[0])
            || !current.matches("mng-ota-[1-9][0-9]{0,8}") || !current.equals(f[1])
            || !Integer.toString(Integer.parseInt(current.substring(8))+1).equals(f[2])
            || !f[3].matches("[a-f0-9]{64}")) throw new IOException("OTA target");
        if(zip!=null) {
            String actual=String.format(java.util.Locale.ROOT,"%064x",
                new java.math.BigInteger(1,MessageDigest.getInstance("SHA-256").digest(zip)));
            if(!actual.equals(f[3])) throw new IOException("OTA digest");
        }
    }

    private static void checkBridge(java.nio.file.Path bridge,byte[] der)
            throws IOException,java.security.GeneralSecurityException {
        if(java.nio.file.Files.size(bridge)!=3305719) throw new IOException("Missing bridge");
        java.nio.file.Path detached=bridge.resolveSibling(bridge.getFileName()+".sig");
        if(java.nio.file.Files.size(detached)!=256) throw new IOException("Bridge signature length");
        byte[] bytes=java.nio.file.Files.readAllBytes(bridge);
        String hash=String.format(java.util.Locale.ROOT,"%064x",new java.math.BigInteger(1,
                MessageDigest.getInstance("SHA-256").digest(bytes)));
        if(!"33cf35c2f1e29fbc03975f7aef45a769af1b4a017c1493ac838a6e1dcf75e35a".equals(hash))
            throw new IOException("Bridge mismatch");
        java.security.Signature signer=java.security.Signature.getInstance("SHA256withRSA");
        signer.initVerify(java.security.KeyFactory.getInstance("RSA").generatePublic(
            new java.security.spec.X509EncodedKeySpec(der)));
        signer.update(bytes);
        if(!signer.verify(java.nio.file.Files.readAllBytes(detached))) throw new IOException("Bridge signature");
    }


 static int delaySeconds(int failures) {
   return failures == 0 ? 15 : 60;
 }
 public static void main(String[] args) throws Exception {
   int failures=0;
   for(;;) {
     Thread.sleep(delaySeconds(failures)*1000L);
     try {fetchOnce(); return;}
     catch(IOException e) {
       String message=e.getMessage();
       boolean missing="OTA HTTP 404".equals(message);
       boolean transientError=e instanceof java.net.UnknownHostException ||
           e instanceof java.net.SocketTimeoutException || e instanceof java.net.ConnectException ||
           e instanceof java.net.NoRouteToHostException ||
           (message!=null && message.matches("OTA HTTP (408|429|5[0-9]{2})"));
       if(!missing && !transientError)throw e;
       failures=1;
       System.err.println("K518OTA "+(missing?"no next release":"network unavailable")
                          +"; retry in "+delaySeconds(failures)+"s");
     }
   }
 }
 static void fetchOnce() throws Exception {

   byte[] pin=Files.readAllBytes(Path.of("/system_ext/etc/android17-mng/firmware"));
   String marker=Files.readString(Path.of("/system/etc/k518-mng-version")).trim();
   if(!marker.matches("mng-ota-[1-9][0-9]{0,8}") || Integer.parseInt(marker.substring(8))>=999999999)return;
   checkBridge(Path.of("/system_ext/etc/android17-mng/k518-mng-bridge.zip"),pin);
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
   try(android.net.LocalSocket sock=new android.net.LocalSocket()) {
     sock.connect(new android.net.LocalSocketAddress("/dev/socket/k518_ota",android.net.LocalSocketAddress.Namespace.FILESYSTEM));
     sock.setSoTimeout(60000);
     DataOutputStream out=new DataOutputStream(sock.getOutputStream());
     out.writeInt(m.length); out.writeInt(z.length);out.write(m);out.write(a);out.write(z);out.write(s);out.flush();
     int rc=sock.getInputStream().read();
     System.err.println("K518OTA result "+rc);
   } catch(IOException e) { throw new IOException("local delivery uncertain",e); }
 }
}
