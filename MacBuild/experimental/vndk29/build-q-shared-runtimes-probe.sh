#!/bin/bash
# Experimental Q compiler runtimes from sources and a previously built target graph.
# ELF and device behavior must be checked before using the payload in firmware.
set -euo pipefail
[[ $# == 8 ]] || { echo "Usage: $0 Q_SOURCE COMPILER_RT GCC_SOURCE LLVM_PREFIX NDK LLD SOONG_OUT NEW_OUTPUT" >&2; exit 2; }
here=$(cd "$(dirname "$0")" && pwd -P)
q=$(cd "$1" && pwd -P)
rt=$(cd "$2" && pwd -P)
gcc=$(cd "$3" && pwd -P)
llvm=$(cd "$4" && pwd -P)
ndk=$(cd "$5" && pwd -P)
ld=$(cd "$(dirname "$6")" && pwd -P)/$(basename "$6")
soong=$(cd "$7" && pwd -P)
mkdir "$8"
out=$(cd "$8" && pwd -P)
work=$(mktemp -d "$out/.q-shared.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
export TMPDIR="$work" TMP="$work" TEMP="$work"
K518_GCC_DYNAMIC_MEMORY=1 K518_GCC_EMUTLS=0 bash "$here/build-q-gcc-runtime-probe.sh" "$q" "$gcc" "$llvm" "$work/gcc-min"
K518_GCC_DYNAMIC_MEMORY=1 K518_GCC_EMUTLS=1 bash "$here/build-q-gcc-runtime-probe.sh" "$q" "$gcc" "$llvm" "$work/gcc-full"
bash "$here/compile-q-scudo-minimal.sh" "$rt" "$q/bionic" "$work/scudo"
o="$soong/.intermediates"
export K518_SCUDO_LOCAL_MAP="$here/q-scudo-local-dynamic-memory-probe.map"
bash "$here/link-q-scudo-minimal.sh" "$ld" "$work/scudo/objects" "$work/scudo/new-delete.o" \
    "$o/bionic/libc/crtbegin_so/android_arm_armv7-a-neon_vendor/crtbegin_so.o" "$work/gcc-min/gcc-rt.a" \
    "$o/bionic/libc/libc.llndk/android_arm_armv7-a-neon_vendor_shared/libc.so" \
    "$o/bionic/libdl/libdl.llndk/android_arm_armv7-a-neon_vendor_shared/libdl.so" \
    "$o/system/core/liblog/liblog.llndk/android_arm_armv7-a-neon_vendor_shared/liblog.so" "$work/minimal"
"$llvm/bin/llvm-ar" qc "$work/empty.a"
export K518_Q_GCC_ARCHIVE="$work/gcc-full/gcc-rt.a" K518_Q_UNWIND_ARCHIVE="$work/empty.a" K518_SCUDO_KEEP_SYMBOLS="$here/q-scudo-keep-probe.txt"
bash "$here/build-q-scudo-ubsan-shared.sh" "$rt" "$ndk" "$q" "$soong" "$work/scudo" "$work/full"
mkdir "$work/payload"
cp "$work/minimal/libclang_rt.scudo_minimal-arm-android.so" "$work/full/libclang_rt.scudo-arm-android.so" "$work/full/libclang_rt.ubsan_standalone-arm-android.so" "$work/payload/"
mv "$work/payload" "$out/payload"
shasum -a 256 "$out/payload/"*.so
