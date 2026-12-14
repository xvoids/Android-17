from pathlib import Path
import io,tarfile,hashlib
a=Path('plat_sepolicy.cil').read_bytes()
m=Path('mapping').read_bytes()
def sha(d):return hashlib.sha256(d).hexdigest()
assert sha(a+m)=='765b0aed9c4dcf5ad31dbc9f0d89e39e86adbc9963c26809622a4434d054d416'
a+=Path('watchdog.cil').read_bytes()
with tarfile.open('add.tar','w') as t:
 for name,data in [('system',None),('system/etc',None),('system/etc/selinux',None),('system/etc/selinux/plat_sepolicy.cil',a),('system/etc/selinux/plat_sepolicy_and_mapping.sha256',(sha(a+m)+'\n').encode())]:
  h=tarfile.TarInfo(name); h.mtime=1796072400
  typ='sepolicy_file' if name.endswith('.cil') else 'system_file'
  h.pax_headers={'SCHILY.xattr.security.selinux':'u:object_r:'+typ+':s0\0'}
  if data is None:h.mode=0o755;h.type=tarfile.DIRTYPE;t.addfile(h)
  else:h.size=len(data);t.addfile(h,io.BytesIO(data));print(sha(data),name)
