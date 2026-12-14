#!/bin/bash
set -euo pipefail

if [[ $# != 2 ]]; then
    echo "Usage: $0 AOSP NEW_MODULE_DIRECTORY" >&2
    exit 2
fi
platform=$(cd "$1" && pwd -P)
parent=$(cd "$(dirname "$2")" && pwd -P)
dest="$parent/$(basename "$2")"
[[ ! -e $dest && ! -L $dest ]]
work=$(mktemp -d "$parent/.rkwifi-ctrl.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work/module/include/hardware_legacy"

revision=5a7b23b5e0b4f984718dedfa92bb4d85fa94be73
path=src/USB/patch/for_Rockchip/3229/Android10/orig/framework/opt/net/wifi/libwifi_hal/rk_wifi_ctrl.cpp
curl -fsSL "https://raw.githubusercontent.com/radxa-pkg/aic8800/$revision/$path" -o "$work/original.cpp"
(cd "$work" && printf '%s  original.cpp\n' 8beb9aca234f66edba12048fb5f695e412fae2e9b1ba7f921e3d73d073f08c0f | shasum -a 256 -c -)
sed '/#include <cutils\/misc.h>/d; /#include <cutils\/properties.h>/d; /#include <errno.h>/a\
#include <stdio.h>\
#include <string.h>
' "$work/original.cpp" > "$work/module/rk_wifi_ctrl.cpp"
printf '%s\n' '#pragma once' 'extern "C" int check_wifi_chip_type_string(char *type);' > "$work/module/include/hardware_legacy/rk_wifi.h"
sed 's@"../assembly.h"@"assembly.h"@' "$platform/external/compiler-rt/lib/builtins/arm/aeabi_memset.S" > "$work/module/aeabi_memset.S"
cp "$platform/external/compiler-rt/lib/builtins/assembly.h" "$work/module/"
cat > "$work/module/Android.bp" <<'BP'
cc_library_shared {
    name: "librkwifi-ctrl",
    vendor: true,
    compile_multilib: "32",
    srcs: ["rk_wifi_ctrl.cpp"],
    local_include_dirs: ["include"],
    export_include_dirs: ["include"],
    shared_libs: ["libbase"],
    cflags: ["-fno-sized-deallocation", "-Wno-format"],
    arch: {
        arm: {
            srcs: ["aeabi_memset.S"],
        },
    },
}
BP
mv -n "$work/module" "$dest"
test ! -e "$work/module"
