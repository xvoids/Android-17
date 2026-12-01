#!/usr/bin/env bash
set -eu
here=$(cd "$(dirname "$0")" && pwd)
dst="$here/../out/thermal"
mkdir -p "$dst"
cd "${1:?pass AOSP checkout with compiled platform}"
C=prebuilts/clang/host/linux-x86/clang-r584948b
R=prebuilts/vndk/v31/arm
I=$R/include
O=out/soong/.intermediates
G=$O/hardware/interfaces/thermal/1.0/android.hardware.thermal@1.0_genc++_headers/gen
L=$R/arch-arm-armv7-a-neon/shared
flags=()
for d in $(find "$I" -type d \( -name include -o -name gen -o -name include_outside_system \)); do flags+=("-I$d"); done
"$C/bin/clang++" --target=armv7a-linux-androideabi29 -march=armv7-a -mfloat-abi=softfp -mfpu=neon -std=c++17 -fno-rtti -fno-exceptions -fPIE -O2 -nostdlib -nostdinc++ -isystem "$C/android_libc++/platform/arm/include/c++/v1" -isystem bionic/libc/include -isystem bionic/libc/kernel/uapi -isystem bionic/libc/kernel/uapi/asm-arm -isystem bionic/libc/kernel/android/uapi -I"$I/system/libfmq/base" -Isystem/logging/liblog/include -I"$G" "${flags[@]}" -c "$here/thermal.cpp" -o "$dst/service.o"
"$C/bin/clang++" --target=armv7a-linux-androideabi29 -fuse-ld=lld -nostdlib -pie -Wl,--dynamic-linker,/system/bin/linker "$O/bionic/libc/crtbegin_dynamic/android_arm_armv7-a-neon/crtbegin_dynamic.o" "$dst/service.o" -L"$L/vndk-core" -L"$L/vndk-sp" -Lout/target/product/generic/system/lib -l:android.hardware.thermal@1.0.so -lhidlbase -lutils -lc++ "$O/bionic/libc/libc/android_arm_armv7-a-neon_shared/libc.so" "$O/bionic/libm/libm/android_arm_armv7-a-neon_shared/libm.so" "$O/bionic/libdl/libdl/android_arm_armv7-a-neon_shared/libdl.so" "$C/lib/clang/22/lib/linux/libclang_rt.builtins-arm-android.a" "$O/bionic/libc/crtend_android/android_arm_armv7-a-neon/crtend_android.o" -o "$dst/k518-thermal"
