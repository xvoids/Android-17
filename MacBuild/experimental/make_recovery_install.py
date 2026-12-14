"""Create a signed, read-only K518 system preflight for Rockchip recovery."""
import argparse
import io
import struct
import subprocess
import zipfile
from pathlib import Path
from k518_stream import manifest, MAGIC

CHECK = """#!/sbin/sh
set -eu
bb=/sbin/busybox
dir=/tmp/k518-transfer
result=/cache/recovery/k518-check
echo START > "$result"
[ "$($bb cat /sys/class/block/mmcblk1/size)" = 30535680 ]
[ "$($bb cat /sys/class/block/mmcblk1p11/start)" = 745472 ]
[ "$($bb cat /sys/class/block/mmcblk1p11/size)" = 4194304 ]
[ "$($bb readlink -f /dev/block/platform/ff0f0000.dwmmc/by-name/system)" = /dev/block/mmcblk1p11 ]
$bb grep -q '^tmpfs /tmp tmpfs ' /proc/mounts
echo READY > "$result"
i=0
while [ ! -f "$dir/complete" ]; do
    [ "$i" -lt 300 ] || exit 1
    i=$((i+1))
    $bb sleep 1
done
[ "$($bb wc -c < "$dir/image")" -eq 973078528 ]
echo '@DIGEST@  /tmp/k518-transfer/image' | $bb sha256sum -c -
echo 'WRITING @DIGEST@' > "$result"
$bb sync
while :; do
    if $bb dd if="$dir/image" of=/dev/block/mmcblk1p11 bs=1048576 count=928 conv=notrunc &&
       $bb sync &&
       $bb dd if=/dev/block/mmcblk1p11 bs=1048576 count=928 | $bb sha256sum | $bb grep -q '^@DIGEST@ '; then
        echo 'PASS @DIGEST@' > "$result"
        $bb sync
        exit 0
    fi
    echo 'RETRY @DIGEST@' > "$result"
    $bb sync
    $bb sleep 5
done
"""


def signed_zip(script, cert, key):
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, 'w') as archive:
        archive.writestr('META-INF/com/google/android/update-binary', script)
    content = buf.getvalue()[:-2]
    signature = subprocess.check_output([
        'openssl', 'cms', '-sign', '-binary', '-noattr', '-md', 'sha256',
        '-signer', cert, '-inkey', key, '-outform', 'DER'], input=content)
    length = struct.pack('<H', len(signature) + 6)
    trailer = length + signature + length + b'\xff\xff' + length
    if b'PK\x05\x06' in trailer:
        raise ValueError('Ambiguous ZIP footer')
    return content + trailer


if __name__ == '__main__':
    args = argparse.ArgumentParser(description=__doc__)
    for name in ('image', 'certificate', 'key', 'output'):
        args.add_argument(name, type=Path)
    opt = args.parse_args()
    digest = manifest(opt.image)[len(MAGIC):len(MAGIC)+32].hex()
    package = signed_zip(CHECK.replace('@DIGEST@', digest), opt.certificate, opt.key)
    with opt.output.open('xb') as f:
        f.write(package)
    print(digest)
