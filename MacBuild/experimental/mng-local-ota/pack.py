from pathlib import Path
import io,tarfile,hashlib
def sha(d):return hashlib.sha256(d).hexdigest()
with tarfile.open('add.tar','w') as t:
 for name,data in [('system',None),('system/etc',None),('system/etc/k518-mng-version',b'mng-ota-1\n')]:
  h=tarfile.TarInfo(name); h.mtime=1796072400
  typ='sepolicy_file' if name.endswith('.cil') else 'system_file'
  h.pax_headers={'SCHILY.xattr.security.selinux':'u:object_r:'+typ+':s0\0'}
  if data is None:h.mode=0o755;h.type=tarfile.DIRTYPE;t.addfile(h)
  else:h.size=len(data);t.addfile(h,io.BytesIO(data));print(sha(data),name)
