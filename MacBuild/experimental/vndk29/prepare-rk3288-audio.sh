#!/usr/bin/env bash
# Stage the RK3288 audio HAL for the experimental K518 Soong build.
set -euo pipefail

if (( $# != 1 )); then
    echo "usage: $0 AOSP_DIR" >&2
    exit 2
fi
aosp=$(cd "$1" && pwd -P)
target="$aosp/device/tcn/k518/rk3288-audio"
repo=TinkerBoard-Android/rockchip-android-rk-hardware-rockchip-audio
revision=997bbe87ff092f54fd0e271bb8fe75fd39833237
test -f "$aosp/device/tcn/k518/vendor.mk"
test ! -e "$target"
work=$(mktemp -d "$aosp/device/tcn/k518/.rk3288-audio.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
curl -fsSL "https://codeload.github.com/$repo/tar.gz/$revision" |
    tar -xz --strip-components=1 -C "$work"
source_dir="$work/tinyalsa_hal"
test -f "$source_dir/audio_hw.c"
rm -- "$source_dir/Android.mk"
sed -i "" -e "/^#include <speex\/speex.h>$/d" \
    -e "/^[[:space:]]*\.flag = HW_PARAMS_FLAG_[N]*LPCM,$/d" "$source_dir/audio_hw.h"
cat > "$source_dir/Android.bp" <<'BP'
cc_library_shared {
    name: "audio.primary.rk30board",
    vendor: true,
    relative_install_path: "hw",
    compile_multilib: "32",
    srcs: ["audio_hw.c", "alsa_route.c", "alsa_mixer.c", "audio_hw_hdmi.c"],
    header_libs: ["libhardware_headers", "libhardware_legacy_headers"],
    static_libs: ["k518-speex-denoise"],
    shared_libs: ["liblog", "libcutils", "libtinyalsa", "libaudioutils", "libaudioroute", "libhardware_legacy", "libspeexresampler"],
    cflags: ["-Wno-unused-parameter"],
}
BP
git -C "$aosp/external/speex" apply "$(dirname "$0")/rk3288-speex-denoise.patch"
mv -- "$source_dir" "$target"
