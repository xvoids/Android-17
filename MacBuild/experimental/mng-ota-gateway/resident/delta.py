import os,hashlib,base64,subprocess,sys
from pathlib import Path
from make_recovery_install import signed_zip
base='640d7b4b887861e785872fd07a444361961546e8e5003921b2c152a3c2ede037'
new='935099840e3db917baf55452846c27fb28f854279e22aef0bfde88d783ce9e5c'
def sha(b):return hashlib.sha256(b).hexdigest()
a=Path(sys.argv[1]).read_bytes()
b=Path(sys.argv[2]).read_bytes()[-len(a):]
assert len(a)==973078528 and sha(a)==base and sha(b)==new
blocks=[i for i in range(len(a)//4096) if a[i*4096:i*4096+4096]!=b[i*4096:i*4096+4096]]
print(len(blocks));assert len(blocks)<2200 and blocks[0]==0
script="""#!/sbin/sh
set -eu
export TMPDIR=/tmp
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
new='935099840e3db917baf55452846c27fb28f854279e22aef0bfde88d783ce9e5c'
[ "$(hash)" = "$old" ] || exit 1
dir=/tmp/k518delta
$bb mkdir "$dir"
cd "$dir"
"""
groups=[]
for i in blocks:
 if groups and groups[-1][0]!=0 and sum(groups[-1])==i and groups[-1][1]<128:groups[-1][1]+=1
 else:groups.append([i,1])
print(groups)
for i,n in reversed(groups):
 s=slice(4096*i,4096*(i+n))
 script+=f"""$bb dd if="$dev" of=old{i} bs=4096 skip={i} count={n}
echo '{sha(a[s])}  old{i}' | $bb sha256sum -c -
$bb base64 -d >new{i} <<'ENDDATA'
{base64.encodebytes(b[s]).decode()}ENDDATA
echo '{sha(b[s])}  new{i}' | $bb sha256sum -c -
"""
script+="""
write_set() {
 for i in @BLOCKS@; do
  $bb dd if="$1$i" of="$dev" bs=4096 seek=$i conv=notrunc || return 1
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
script=script.replace('@BLOCKS@',' '.join([str(i) for i,n in reversed(groups)])).replace('@OLD@',base).replace('@NEW@',new)
Path('installer.sh').write_text(script)
cert,key=sys.argv[3:5]
Path('delta.zip').write_bytes(signed_zip(script,cert,key))
subprocess.run(['openssl','dgst','-sha256','-sign',key,'-out','delta.zip.sig','delta.zip'],check=True)
