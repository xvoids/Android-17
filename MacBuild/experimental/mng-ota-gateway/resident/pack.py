from pathlib import Path
import io,tarfile,hashlib
def read(n):return Path(n).read_bytes()
sha=lambda b:hashlib.sha256(b).hexdigest()
assert sha(read('plat')+read('map'))=='818222ee4d8c506bee9816c31dc6ae2ab52d83d68f0a96f5fdc75c5a4d68b4bf'
x='system/system_ext/'
p=read('candidate')
files={'system/etc/init/k518-wifi.rc':read('../next/wifi.rc').replace(b'    write',b'    restorecon /sys/module/firmware_class/parameters/path\n    write'), 'system/etc/selinux/plat_sepolicy.cil':p,'system/etc/selinux/plat_sepolicy_and_mapping.sha256':(sha(p+read('map'))+'\n').encode(),x+'etc/init/android17-mng.rc':read('mng.rc')+read('services.rc'),x+'etc/selinux/system_ext_property_contexts':read('prop')+b'\nsys.k518.ota_verified u:object_r:k518_mng_restart_prop:s0 exact bool\n',x+'bin/android17-mng-ota':read('android17-mng'),x+'etc/android17-mng/ota.dex':read('classes.dex')}
for s in ('','.sig'):files[x+'etc/android17-mng/k518-mng-bridge.zip'+s]=read('../../autonomous/bridge.zip'+s)
dirs={str(d) for f in files for d in Path(f).parents if str(d)!='.'}
with tarfile.open('add.tar','w') as t:
 for name in sorted(dirs|set(files)):
  h=tarfile.TarInfo(name); h.mtime=1796072400
  typ='sepolicy_file' if name.endswith('.cil') else 'property_contexts_file' if name.endswith('property_contexts') else 'android17_mng_exec' if name.endswith('android17-mng-ota') else 'system_file'
  h.pax_headers={'SCHILY.xattr.security.selinux':'u:object_r:'+typ+':s0\0'}
  if name in dirs:h.mode=0o751 if name==x+'bin' else 0o755;h.gid=2000 if name==x+'bin' else 0;h.type=tarfile.DIRTYPE;t.addfile(h)
  else:
   data=files[name]; h.size=len(data);h.mode=0o700 if typ=='android17_mng_exec' else 0o644;t.addfile(h,io.BytesIO(data))
