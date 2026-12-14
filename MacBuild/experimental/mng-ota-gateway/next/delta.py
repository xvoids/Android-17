import os,hashlib,base64,subprocess,sys
from pathlib import Path
from make_recovery_install import signed_zip
base='42288f27ba91a2fc312c92501aab6fa6d0262964d2e3398b62e8db2b96946440'
new='640d7b4b887861e785872fd07a444361961546e8e5003921b2c152a3c2ede037'
def sha(b):return hashlib.sha256(b).hexdigest()
a=Path(sys.argv[1]).read_bytes()
b=Path(sys.argv[2]).read_bytes()[-len(a):]
assert len(a)==973078528 and sha(a)==base and sha(b)==new
blocks=[i for i in range(len(a)//4096) if a[i*4096:i*4096+4096]!=b[i*4096:i*4096+4096]]
print(len(blocks));assert len(blocks)<128 and blocks[0]==0
script="""#!/sbin/sh
set -eu
bb=/sbin/busybox
dev=/dev/block/mmcblk1p11
result=/cache/recovery/k518-check
echo PREFLIGHT > "$result"
[ "$($bb cat /sys/class/block/mmcblk1/size)" = 30535680 ]
[ "$($bb cat /sys/class/block/mmcblk1p11/start)" = 745472 ]
[ "$($bb cat /sys/class/block/mmcblk1p11/size)" = 4194304 ]
[ "$($bb readlink -f /dev/block/platform/ff0f0000.dwmmc/by-name/system)" = "$dev" ]
! $bb grep -q 'mmcblk1p11 ' /proc/mounts || exit 1
hash() { $bb dd if="$dev" bs=1048576 count=928 | $bb sha256sum | $bb cut -d' ' -f1; }
old=@OLD@
new='640d7b4b887861e785872fd07a444361961546e8e5003921b2c152a3c2ede037'
[ "$(hash)" = "$old" ] || exit 1
dir=/tmp/k518delta
$bb mkdir "$dir"
cd "$dir"
"""
for i in reversed(blocks):
 s=slice(4096*i,4096*i+4096)
 script+=f"""$bb dd if="$dev" of=old{i} bs=4096 skip={i} count=1
echo '{sha(a[s])}  old{i}' | $bb sha256sum -c -
echo '{base64.b64encode(b[s]).decode()}' | $bb base64 -d >new{i}
echo '{sha(b[s])}  new{i}' | $bb sha256sum -c -
"""
script+="""
write_set() {
 for i in @BLOCKS@; do
  $bb dd if="$1$i" of="$dev" bs=4096 seek=$i count=1 conv=notrunc || return 1
 done
 $bb sync
}
echo WRITING > "$result"
if write_set new && [ "$(hash)" = "$new" ]; then
 echo "PASS $new" > "$result"
 $bb sync
 exit 0
fi
echo ROLLBACK > "$result"
write_set old
[ "$(hash)" = "$old" ]
echo "ROLLED_BACK $old" > "$result"
$bb sync
exit 1
"""
script=script.replace('@BLOCKS@',' '.join(map(str,reversed(blocks)))).replace('@OLD@',base).replace('@NEW@',new)
Path('installer.sh').write_text(script)
cert,key=sys.argv[3:5]
Path('delta.zip').write_bytes(signed_zip(script,cert,key))
subprocess.run(['openssl','dgst','-sha256','-sign',key,'-out','delta.zip.sig','delta.zip'],check=True)
