#!/usr/bin/env bash
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
dst=$(mktemp -d "${1:-/tmp}/k518-kernel16.XXXXXXXX")
mkdir "$dst/linux" "$dst/out"
tar --zstd -C "$dst/linux" -xf "$here/../.cache/linux-source.tar.zst"
# Match the independent build times embedded by the original Mali object and default cpio.
export SOURCE_DATE_EPOCH=1796043004 TZ=UTC
sed -i 's/^timestamp=$/KBUILD_BUILD_TIMESTAMP=@1796031731\ntimestamp=/' "$dst/linux/usr/gen_initramfs.sh"
cp "$here/config" "$dst/out/.config"
export ARCH=arm CROSS_COMPILE=arm-linux-gnueabihf- KBUILD_BUILD_VERSION=16
export KBUILD_BUILD_USER=root KBUILD_BUILD_HOST=lima-k518-android17
export KBUILD_BUILD_TIMESTAMP="Tue Dec 1 02:58:31 MSK 2026"
make CC=/usr/bin/arm-linux-gnueabihf-gcc -C "$dst/linux" O="$dst/out" olddefconfig
make CC=/usr/bin/arm-linux-gnueabihf-gcc -C "$dst/linux" O="$dst/out" -j"${JOBS:-8}" zImage modules
hash=d3cef533c6801ba6b6912601c1002d784858111c1c750a10c7ef8b49749f63e4
echo "$hash  $dst/out/arch/arm/boot/zImage" | sha256sum -c -
mkdir -p "$here/../out"
cp "$dst/out/arch/arm/boot/zImage" "$here/../out/zImage"
if [[ ${K518_BUILD_RADIO:-0} == 1 ]]; then
    "$here/../radio/build" "$dst/linux" "$dst/out" "$here/../out/radio"
fi
