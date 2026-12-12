#!/usr/bin/env bash
# Stage the experimental source-only Realtek Bluetooth vendor library.
set -euo pipefail

if (( $# != 1 )); then
    echo "usage: $0 AOSP_DIR" >&2
    exit 2
fi
here=$(cd "$(dirname "$0")" && pwd -P)
aosp=$(cd "$1" && pwd -P)
board="$aosp/device/tcn/k518"
target="$board/realtek-bluetooth"
test -f "$board/vendor.mk"
[[ ! -e $target && ! -L $target ]]
work=$(mktemp -d "$board/.realtek-bluetooth.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
repo=TinkerBoard-Android/rockchip-android-hardware-realtek
revision=4186ab6687e85043c725b7f6a5c40cd38cebbd9b
curl -fsSL "https://codeload.github.com/$repo/tar.gz/$revision" |
    tar -xz --strip-components=4 -C "$work" --include '*/rtkbt/code/libbt-vendor/*'
test -f "$work/src/bt_vendor_rtk.c"
find "$work" -name Android.mk -type f -delete
sed -i '' 's/rtk_socket_accept(socketfd)/rtk_socket_accept(int socketfd)/' "$work/src/rtk_btservice.c"
grep -q 'rtk_socket_accept(int socketfd)' "$work/src/rtk_btservice.c"
cp "$here/realtek-bluetooth.Android.bp" "$work/Android.bp"
mv -- "$work" "$target"
trap - EXIT
