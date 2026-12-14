set -eu
[ "$(cat /sys/class/block/mmcblk1p9/start)" = 483328 ]
[ "$(cat /sys/class/block/mmcblk1p9/size)" = 262144 ]
[ "$(cat /sys/class/block/mmcblk1p9/ro)" = 1 ]
grep -q '^tmpfs /cache tmpfs ' /proc/mounts
d=$(mktemp -d /data/local/tmp/mngcache.XXXXXX)
mount -t ext4 -o ro,noload /dev/block/mmcblk1p9 "$d" || { rmdir "$d"; exit 1; }
trap 'umount "$d"; rmdir "$d"' EXIT
cd /cache/recovery
f=k518-mng-bridge.zip
check() {
 echo "33cf35c2f1e29fbc03975f7aef45a769af1b4a017c1493ac838a6e1dcf75e35a  $1/$f" | sha256sum -c -
 echo "3c0170b1346ca813bd3562bb0a59cb79cc3c9885ca3b861e7d649f3f77edb389  $1/$f.sig" | sha256sum -c -
}
check "$d/recovery"
for n in "$f.sig" "$f"; do
 [ ! -e "$n" ] && [ ! -L "$n" ] || exit 1
 (set -C; umask 077; cat "$d/recovery/$n" >"$n")
 chown system:cache "$n"
 chmod 0640 "$n"
 restorecon "$n"
done
check .
check "/proc/$(pidof system_server)/root/cache/recovery"
