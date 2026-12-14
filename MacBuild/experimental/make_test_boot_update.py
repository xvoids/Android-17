"""Build the signed recovery installer for the TEST BCB kernel transition."""
import argparse
from pathlib import Path
from make_recovery_check import signed_zip

SCRIPT = """#!/sbin/sh
set -eu
bb=/sbin/busybox
boot=/dev/block/mmcblk1p7
dir=/cache/recovery
old=608e27e289dc45b4573e04c4da99c893b346c389da070dd6e104f276b0aa33c3
new=8800741590d442602f6d0e174835e47c7ac5b548b3ace1e84eac816788f45b24
[ "$($bb readlink -f /dev/block/platform/ff0f0000.dwmmc/by-name/boot)" = "$boot" ]
[ "$(cat /sys/class/block/mmcblk1/size)" = 30535680 ]
[ "$(cat /sys/class/block/mmcblk1p7/start)" = 122880 ]
[ "$(cat /sys/class/block/mmcblk1p7/size)" = 65536 ]
verify() {
    echo "$1  $2" | $bb sha256sum -c -
}
$bb cp "$dir/k518-old.img" /tmp/old.img
$bb cp "$dir/k518-new.img" /tmp/new.img
verify "$old" /tmp/old.img
verify "$new" /tmp/new.img
write_boot() {
    $bb dd if="$1" of="$boot" bs=1048576 count=32 conv=notrunc &&
    $bb sync && verify "$2" "$boot"
}
if ! verify "$new" "$boot"; then
    if ! verify "$old" "$boot"; then
        [ "$(cat "$dir/k518-boot-state")" = "writing $new" ]
    fi
    echo "writing $new" > "$dir/k518-boot-state"
    $bb sync
    if ! write_boot /tmp/new.img "$new"; then
        until write_boot /tmp/old.img "$old"; do $bb sleep 5; done
        echo rollback > "$dir/k518-boot-state"
        $bb sync
        exit 1
    fi
fi
echo "verified $new" > "$dir/k518-boot-state"
$bb sync
exit 0
"""

if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ('certificate','key','output'):
        parser.add_argument(name, type=Path)
    args = parser.parse_args()
    with args.output.open('xb') as out:
        out.write(signed_zip(SCRIPT, args.certificate, args.key))
