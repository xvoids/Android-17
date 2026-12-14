#!/bin/bash
# Linux, erofs-utils 1.9.1, Python 3.11+. Run in an empty scratch directory.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
[[ $# = 2 && ! -e sys && ! -e old && ! -e add.tar ]]
cp "$1" old
test "$(sha256sum old | cut -d' ' -f1)" = a93d88d5153e7fe1876a8a530c23e63ccdaebe54c65db2984b8bdf24cac960be
python3 - "$2" <<'PY'
import sys,pathlib,tarfile,hashlib,io
b=pathlib.Path(sys.argv[1]).read_bytes()
assert hashlib.sha256(b).hexdigest()=='f8db3d2bf1bd483c95ab9c82927267d5560ad58df7bfc9f1f375ed870378833f'
with tarfile.open('add.tar','x') as t:
 for name in ['system','system/system_ext','system/system_ext/etc','system/system_ext/etc/android17-mng','system/system_ext/etc/android17-mng/firmware']:
  h=tarfile.TarInfo(name);h.mtime=1796072400;h.pax_headers={'SCHILY.xattr.security.selinux':'u:object_r:system_file:s0\0'}
  if name.endswith('firmware'):
   h.size=len(b);t.addfile(h,io.BytesIO(b))
  else:h.mode=0o755;h.type=tarfile.DIRTYPE;t.addfile(h)
PY
cp old sys
truncate -s $((234332*4096)) sys
mkfs.erofs --all-root --incremental=data -Eforce-inode-extended -T 1796072400 -x0 --tar=f -b4096 sys <add.tar
test "$(stat -c%s sys)" -le 973078528
truncate -s 973078528 sys
python3 "$here/root.py"
fsck.erofs --extract sys
echo 'e2ea8399fcffe1ea5d593cd1a36f2e70e5bf1426d74135fce65e53afe019316f  sys' | sha256sum -c -
