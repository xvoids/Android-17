#!/bin/bash
# Build the ARMv7 Android minimal UBSan runtime consumed by the Q vendor graph.
set -euo pipefail
[[ $# == 4 ]] || { echo "usage: $0 COMPILER_RT BIONIC LLVM_BIN NEW_OUTPUT" >&2; exit 2; }
rt=$(cd "$1" && pwd -P)
bionic=$(cd "$2" && pwd -P)
llvm=$(cd "$3" && pwd -P)
mkdir "$4"
out=$(cd "$4" && pwd -P)
work=$(mktemp -d "$out/.compile.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
export TMPDIR="$work"
flags=(--target=armv7a-linux-androideabi29 -march=armv7-a -mfpu=neon -fPIC -O2 -fno-exceptions -fno-rtti -nostdinc++ -I "$rt/lib")
for dir in include kernel/android/uapi kernel/uapi/asm-arm kernel/uapi; do flags+=(-isystem "$bionic/libc/$dir"); done
"$llvm/clang++" "${flags[@]}" -c "$rt/lib/ubsan_minimal/ubsan_minimal_handlers.cc" -o "$work/ubsan_minimal_handlers.o"
"$llvm/llvm-readelf" -h "$work/ubsan_minimal_handlers.o" | grep -E 'Machine:[[:space:]]+ARM$' >/dev/null
"$llvm/llvm-nm" --defined-only "$work/ubsan_minimal_handlers.o" | grep -E ' T __ubsan_handle_add_overflow_minimal$' >/dev/null
archive=libclang_rt.ubsan_minimal-arm-android.a
"$llvm/llvm-ar" crsD "$work/$archive" "$work/ubsan_minimal_handlers.o"
mv "$work/$archive" "$out/"
