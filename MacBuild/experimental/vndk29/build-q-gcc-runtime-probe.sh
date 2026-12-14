#!/bin/bash
# Experimental ARM runtime archive; does not establish GCC ABI or runtime parity.
set -euo pipefail
[[ $# == 4 ]] || { echo "Usage: $0 Q_SOURCE GCC_SOURCE LLVM_PREFIX NEW_OUTPUT" >&2; exit 2; }
q=$(cd "$1" && pwd -P)
gcc=$(cd "$2" && pwd -P)
llvm=$(cd "$3" && pwd -P)
[[ $(git -C "$gcc" rev-parse HEAD) == 7fc85b5c7cbbab59b0dbae07441a2d02f0c527ee ]]
mkdir "$4"
out=$(cd "$4" && pwd -P)
work=$(mktemp -d "$out/.gcc-probe.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
export TMPDIR="$work" TMP="$work" TEMP="$work"
lib="$gcc/gcc-4.9/libgcc"
arm="$lib/config/arm"
ln -s "$arm/unwind-arm.h" "$work/unwind.h"
git -C "$gcc" show HEAD:gcc-4.9/gcc/ginclude/unwind-arm-common.h > "$work/unwind-arm-common.h"
printf '/* Diagnostic target configuration; not validated against GCC configure. */\n' > "$work/tconfig.h"
printf '#include <stddef.h>\n#include <stdint.h>\n#include <stdlib.h>\n#include <string.h>\n' > "$work/tsystem.h"
flags=(--target=armv7a-linux-androideabi29 -march=armv7-a -mfpu=neon -fPIC -O2 -I"$work" -I"$lib" -I"$arm")
for h in include kernel/android/uapi kernel/uapi/asm-arm kernel/uapi; do flags+=(-isystem "$q/bionic/libc/$h"); done
for src in config/arm/unwind-arm.c config/arm/pr-support.c unwind-c.c config/arm/bpabi.c config/arm/libunwind.S; do
    /usr/bin/clang "${flags[@]}" -c "$lib/$src" -o "$work/$(basename "$src").o"
done
if [[ ${K518_GCC_EMUTLS:-0} == 1 ]]; then
    printf '#define SUPPORTS_WEAK 1\n' > "$work/tconfig.h"
    for header in coretypes.h tm.h libgcc_tm.h; do printf '/* Diagnostic target configuration. */\n' > "$work/$header"; done
    ln -s "$lib/gthr-posix.h" "$work/gthr-default.h"
    /usr/bin/clang "${flags[@]}" -c "$lib/emutls.c" -o "$work/gcc-emutls.o"
fi
/usr/bin/clang "${flags[@]}" -DL_dvmd_lnx -E -x assembler-with-cpp "$arm/lib1funcs.S" -o "$work/gcc-div0.s"
# GCC declares these two entry points weak before ARM_FUNC_START.
# LLVM rejects the macro changing their binding back to global.
sed '/^[[:space:]]*\.macro ARM_FUNC_START /,/^[[:space:]]*\.endm/ { /^[[:space:]]*\.globl /d; }' "$work/gcc-div0.s" > "$work/llvm-div0.s"
/usr/bin/clang --target=armv7a-linux-androideabi29 -march=armv7-a -mfpu=neon -c "$work/llvm-div0.s" -o "$work/gcc-div0.o"
"$llvm/bin/llvm-nm" --defined-only "$work/gcc-div0.o" > "$work/div0.syms"
for sym in __aeabi_idiv0 __aeabi_ldiv0; do grep -q " W $sym$" "$work/div0.syms"; done
archive="$work/gcc-rt.a"
builtins="$q/k518-runtime-arm/libclang_rt.builtins-arm-android.a"
for path in "$archive" "$builtins" "$work"; do [[ $path =~ ^/[A-Za-z0-9_./+-]+$ ]]; done
{
    printf 'CREATE %s\nADDLIB %s\n' "$archive" "$builtins"
    for obj in "$work"/*.o; do printf 'ADDMOD %s\n' "$obj"; done
    printf 'SAVE\nEND\n'
} | "$llvm/bin/llvm-ar" -M
"$llvm/bin/llvm-ar" d "$archive" aeabi_div0.c.o
if [[ ${K518_GCC_EMUTLS:-0} == 1 ]]; then "$llvm/bin/llvm-ar" d "$archive" emutls.c.o; fi
if [[ ${K518_GCC_DYNAMIC_MEMORY:-0} == 1 ]]; then "$llvm/bin/llvm-ar" d "$archive" aeabi_memcpy.S.o aeabi_memset.S.o; fi
"$llvm/bin/llvm-ranlib" "$archive"
"$llvm/bin/llvm-nm" --defined-only "$archive" 2>/dev/null | grep -q ' W __aeabi_idiv0$'
mv "$archive" "$out/gcc-rt.a"
shasum -a 256 "$out/gcc-rt.a"
