#!/bin/bash
set -euo pipefail

if [[ $# != 1 ]]; then
    echo "Usage: $0 NEW_MODULE_DIRECTORY" >&2
    exit 2
fi
parent=$(cd "$(dirname "$1")" && pwd -P)
dest="$parent/$(basename "$1")"
[[ ! -e $dest && ! -L $dest ]]
work=$(mktemp -d "$parent/.realtek-wifi-hal.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
repo=https://github.com/TinkerBoard-Android/rockchip-android-hardware-realtek.git
revision=4186ab6687e85043c725b7f6a5c40cd38cebbd9b
git clone --depth 1 --filter=blob:none --single-branch --branch android12-rockchip --sparse "$repo" "$work/source"
git -C "$work/source" fetch --depth 1 origin "$revision"
git -C "$work/source" checkout --detach "$revision"
test "$(git -C "$work/source" rev-parse HEAD)" = "$revision"
git -C "$work/source" sparse-checkout set wlan/wifi_hal
mkdir "$work/module"
cp "$work/source/wlan/wifi_hal/"*.{cpp,h} "$work/module/"
for component in logger offload rtt; do
    sed -i '' '/^#include <netlink-private\//d' "$work/module/rtw_wifi_$component.cpp"
done
cat > "$work/module/Android.bp" <<'BP'
cc_library_static {
    name: "libwifi-hal-rtk",
    vendor: true,
    compile_multilib: "32",
    srcs: [
        "common.cpp",
        "cpp_bindings.cpp",
        "rtw_wifi_gscan.cpp",
        "rtw_wifi_hal.cpp",
        "rtw_wifi_llstats.cpp",
        "rtw_wifi_logger.cpp",
        "rtw_wifi_offload.cpp",
        "rtw_wifi_rtt.cpp",
    ],
    header_libs: ["wifi_legacy_headers"],
    include_dirs: [
        "hardware/interfaces/wifi/legacy_headers/include/hardware_legacy",
        "external/wpa_supplicant_8/src/drivers",
    ],
    shared_libs: ["libnl", "liblog", "libutils"],
    cflags: ["-include", "unistd.h", "-fno-sized-deallocation", "-Wno-error"],
}
BP
mv -n "$work/module" "$dest"
test ! -e "$work/module"
