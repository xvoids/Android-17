#!/bin/bash
# Stage native host tools at the locations expected by the legacy Q graph.
set -euo pipefail
[[ $# == 3 ]] || { echo "Usage: $0 Q_SOURCE ANDROID17_SOURCE LLVM_PREFIX" >&2; exit 2; }
root=$(cd "$1" && pwd -P)
aosp=$(cd "$2" && pwd -P)
llvm=$(cd "$3" && pwd -P)
toolroot="$root/prebuilts/build-tools/darwin-x86/bin"
gccbin="$root/prebuilts/gcc/darwin-x86/arm/arm-linux-androideabi-4.9/bin"
clangroot="$root/prebuilts/clang/host/darwin-x86/clang-r353983c1"
bison_data="$root/prebuilts/build-tools/common/bison"
[[ -f "$aosp/prebuilts/build-tools/common/bison/m4sugar/m4sugar.m4" && -x "$llvm/bin/clang" ]]
for tool in xz m4 flex bison; do
    [[ -x "$aosp/prebuilts/build-tools/darwin-x86/bin/$tool" && ! -e "$toolroot/$tool" && ! -L "$toolroot/$tool" ]]
    lipo -verify_arch arm64 "$aosp/prebuilts/build-tools/darwin-x86/bin/$tool"
done
for tool in nm objcopy objdump readelf strip; do
    [[ -x "$llvm/bin/llvm-$tool" && ! -e "$gccbin/arm-linux-androideabi-$tool" && ! -L "$gccbin/arm-linux-androideabi-$tool" ]]
done
[[ ! -e $clangroot && ! -L $clangroot && ! -e $bison_data && ! -L $bison_data ]]
mkdir -p "$toolroot" "$gccbin" "$(dirname "$clangroot")" "$(dirname "$bison_data")"
for tool in xz m4 flex bison; do cp "$aosp/prebuilts/build-tools/darwin-x86/bin/$tool" "$toolroot/$tool"; done
for tool in nm objcopy objdump readelf strip; do ln -s "$llvm/bin/llvm-$tool" "$gccbin/arm-linux-androideabi-$tool"; done
ln -s "$llvm" "$clangroot"
ln -s "$aosp/prebuilts/build-tools/common/bison" "$bison_data"
