#!/bin/bash
# Inputs: compiler-rt and Bionic android10-gsi source trees, new output directory.
set -euo pipefail
[[ $# == 3 ]] || { echo "usage: bash $0 COMPILER_RT BIONIC NEW_OUTPUT" >&2; exit 2; }
src=$(cd "$1" && pwd -P)
bionic=$(cd "$2" && pwd -P)
mkdir "$3"
cd "$3"
out=$(pwd -P)
mkdir tmp
export TMPDIR="$out/tmp"
ar=$(command -v arm-none-eabi-ar)
ranlib=$(command -v arm-none-eabi-ranlib)
cc=$(xcrun -f clang)
flags="-march=armv7-a -mfpu=neon"
for headers in include kernel/android/uapi kernel/uapi/asm-arm kernel/uapi; do
    flags+=" -isystem '$bionic/libc/$headers'"
done
awk '/^macro\(add_default_target_arch /{p=1} p; p&&/^endmacro/{exit}' "$src/cmake/config-ix.cmake" > arch.cmake
cmake -S "$src/lib/builtins" -B "$out" -G Ninja \
    -DCMAKE_POLICY_VERSION_MINIMUM=3.5 -DCMAKE_SYSTEM_NAME=Linux -DANDROID=ON \
    -DCMAKE_SYSTEM_PROCESSOR=arm -DCMAKE_PROJECT_INCLUDE="$out/arch.cmake" \
    -DCMAKE_C_COMPILER="$cc" -DCMAKE_ASM_COMPILER="$cc" \
    -DCMAKE_C_COMPILER_TARGET=armv7a-linux-androideabi29 \
    -DCMAKE_C_FLAGS="$flags" -DCMAKE_ASM_FLAGS="--target=armv7a-linux-androideabi29 $flags" \
    -DCMAKE_AR="$ar" -DCMAKE_RANLIB="$ranlib" \
    -DCMAKE_C_ARCHIVE_CREATE="$ar qc <TARGET> <LINK_FLAGS> <OBJECTS>" \
    -DCMAKE_C_ARCHIVE_FINISH="$ranlib <TARGET>" \
    -DCMAKE_TRY_COMPILE_TARGET_TYPE=STATIC_LIBRARY -DCMAKE_BUILD_TYPE=Release
archive=lib/linux/libclang_rt.builtins-arm-android.a
cmake --build "$out" --target "$archive"
arm-none-eabi-objdump -f "$archive" | awk '/file format/ {n++; if ($NF!="elf32-littlearm") bad++} END {print n, "archive members"; exit (!n || bad)}'
arm-none-eabi-ld -r -u __aeabi_uidiv -o probe.o "$archive"
arm-none-eabi-nm probe.o | grep ' T __aeabi_uidiv$'
shasum -a 256 "$archive"
