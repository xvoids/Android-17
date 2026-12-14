from pathlib import Path
src=Path('../live/manager.c').read_text()
a=src.index('static int ota_install(')
src=src[:a]+Path('tail.c').read_text()+src[src.index('int main(',a):]
src=src.replace('static int firmware_check(int apply)', 'static int restart_verified(void);\nstatic int firmware_check(int apply)').replace('execl("/system/bin/reboot","reboot",(char*)NULL);\n    return 71;', 'return restart_verified();').replace('"install-ota2")) return ota_install()', '"serve-ota")) return serve_ota()')
src=src.replace('mng-ota-1','mng-ota-2').replace('completed-1','completed-2').replace('1 -> 2','2 -> 3')
src=src.replace('ota_matches(next,length,"6bdb85a27ad15e08f8c65f54ff79373061ba7206caa60b7283e42598fdf5cd2d")','(next && length)').replace('e523b80930e2f3563744d4b74ed057c5e8955c0a3715b7a65e92277e3864d5b8','6bdb85a27ad15e08f8c65f54ff79373061ba7206caa60b7283e42598fdf5cd2d')
src=src.replace('ota_matches(data,n,"6bdb85a27ad15e08f8c65f54ff79373061ba7206caa60b7283e42598fdf5cd2d") && ','')
src=src.replace('"/cache/recovery/k518-mng-bridge.zip','"/system_ext/etc/android17-mng/k518-mng-bridge.zip').replace('recovery\\n--update_package=%s\\n",package','recovery\\n--update_package=/cache/recovery/k518-mng-bridge.zip\\n"')
assert 'return restart_verified();' in src and '--update_package=/cache' in src
Path('manager.c').write_text(src)
s=Path('../live/Fetch.java').read_text().replace('mng-ota-1','mng-ota-2').replace('"/cache/recovery/','"/system_ext/etc/android17-mng/').replace('if(!"mng-ota-2".equals(marker)) throw new IOException("wrong base");','if(!"mng-ota-2".equals(marker))return;')
s=s.replace('public static void main(String[] args) throws Exception {','''public static void main(String[] args) throws Exception {
   for(int i=0;i<8;i++){
     Thread.sleep(15000);
     try {fetchOnce(); return;} catch(IOException e){System.err.println("K518OTA fetch "+e.getClass().getSimpleName());}
   }
 }
 static void fetchOnce() throws Exception {''')
s=s[:s.index('   if(args.length')]+'''   try(android.net.LocalSocket sock=new android.net.LocalSocket()) {
     sock.connect(new android.net.LocalSocketAddress("/dev/socket/k518_ota",android.net.LocalSocketAddress.Namespace.FILESYSTEM));
     sock.setSoTimeout(60000);
     DataOutputStream out=new DataOutputStream(sock.getOutputStream());
     out.writeInt(m.length); out.writeInt(z.length);out.write(m);out.write(a);out.write(z);out.write(s);out.flush();
     int rc=sock.getInputStream().read();
     System.err.println("K518OTA result "+rc);
   }
 }
}
'''
Path('Fetch.java').write_text(s)
