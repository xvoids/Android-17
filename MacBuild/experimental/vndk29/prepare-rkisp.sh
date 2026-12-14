#!/bin/bash
set -euo pipefail

if [[ $# != 1 ]]; then
    echo "Usage: $0 AOSP_DIR" >&2
    exit 2
fi
here=$(cd "$(dirname "$0")" && pwd -P)
board=$(cd "$1/device/tcn/k518" && pwd -P)
target="$board/rkisp"
[[ ! -e $target && ! -L $target ]]
work=$(mktemp -d "$board/.rkisp.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
repo=https://codeload.github.com/TinkerBoard-Android/rockchip-android-hardware-rk29-camera_engine_rkisp
revision=a0963760c31baa33e1fb0fffbce4d123d8e901a5
mkdir "$work/source" "$work/module"
curl -fsSL --retry 3 "$repo/tar.gz/$revision" |
    tar -xz --strip-components=1 -C "$work/source"
(cd "$work/source" && git apply "$here/rkisp-compiler-cxx.patch" "$here/rkisp-metadata-lifetime.patch")
for entry in config.h interface xcore ext plugins modules rkisp; do
    cp -RX "$work/source/$entry" "$work/module/"
done
find "$work/module" \( -name Android.mk -o -name Android.bp -o -name '*.so' -o -name '*.a' \) -delete
cp "$here/rkisp.Android.bp" "$work/module/Android.bp"
mv "$work/module" "$target"
