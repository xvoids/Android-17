from pathlib import Path
import io,tarfile,hashlib
def read(n):return Path(n).read_bytes()
files={'system/etc/selinux/plat_file_contexts':read('../fc')+b'\n/dev/socket/k518_ota -s u:object_r:k518_mng_ota_socket:s0\n','system/system_ext/etc/init/android17-mng.rc':read('../mng.rc')+read('services.rc'),'system/system_ext/etc/android17-mng/fetch.sh':read('fetch.sh')}
dirs={str(d) for f in files for d in Path(f).parents if str(d)!='.'}
with tarfile.open('add.tar','w') as t:
 for name in sorted(dirs|set(files)):
  h=tarfile.TarInfo(name); h.mtime=1796072400
  typ='file_contexts_file' if name.endswith('file_contexts') else 'system_file'
  h.pax_headers={'SCHILY.xattr.security.selinux':'u:object_r:'+typ+':s0\0'}
  if name in dirs:h.mode=0o755;h.type=tarfile.DIRTYPE;t.addfile(h)
  else:
   data=files[name]; h.size=len(data);h.mode=0o700 if typ=='android17_mng_exec' else 0o644;t.addfile(h,io.BytesIO(data))
