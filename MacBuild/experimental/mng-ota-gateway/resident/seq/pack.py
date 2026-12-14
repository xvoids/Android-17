from pathlib import Path
import io,tarfile,hashlib
def read(n):return Path(n).read_bytes()
sha=lambda b:hashlib.sha256(b).hexdigest()
x='system/system_ext/'
files={x+"bin/android17-mng-ota":read("android17-mng"),x+"etc/android17-mng/ota.dex":read("classes.dex")}
dirs={str(d) for f in files for d in Path(f).parents if str(d)!='.'}
with tarfile.open('add.tar','w') as t:
 for name in sorted(dirs|set(files)):
  h=tarfile.TarInfo(name); h.mtime=1796072400
  typ='sepolicy_file' if name.endswith('.cil') else 'property_contexts_file' if name.endswith('property_contexts') else 'android17_mng_exec' if name.endswith('android17-mng-ota') else 'system_file'
  h.pax_headers={'SCHILY.xattr.security.selinux':'u:object_r:'+typ+':s0\0'}
  if name in dirs:h.mode=0o751 if name==x+'bin' else 0o755;h.gid=2000 if name==x+'bin' else 0;h.type=tarfile.DIRTYPE;t.addfile(h)
  else:
   data=files[name]; h.size=len(data);h.mode=0o700 if typ=='android17_mng_exec' else 0o644;t.addfile(h,io.BytesIO(data))
