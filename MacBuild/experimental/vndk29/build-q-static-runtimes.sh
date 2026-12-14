#!/bin/bash
# Build the Q graph's ARM static runtime inputs from compiler-rt sources.
set -euo pipefail
[[ $# == 3 ]] || { echo "Usage: $0 Q_SOURCE_ROOT TOOLCHAIN_COMPILER_RT LLVM_BIN" >&2; exit 2; }
root=$(cd "$1" && pwd -P)
rt=$(cd "$2" && pwd -P)
llvm=$(cd "$3" && pwd -P)
export PATH="$llvm:$PATH"
here=$(cd "$(dirname "$0")" && pwd -P)
module="$root/k518-runtime-arm"
compat="$root/prebuilts/clang/host/linux-x86/clang-r353983c1/lib64/clang/9.0.3/lib/linux"
[[ -f $module/Android.bp && ! -L $module/Android.bp ]]
for target in "$module/libclang_rt.builtins-arm-android.a" "$module/libclang_rt.scudo_minimal-arm-android.a" "$compat/libclang_rt.ubsan_minimal-arm-android.a"; do
    [[ ! -e $target && ! -L $target ]] || { echo "Runtime target exists: $target" >&2; exit 1; }
done
work=$(mktemp -d "$root/.q-arm-runtime.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
export TMPDIR="$work"
bash "$here/build-arm-builtins.sh" "$root/external/compiler-rt" "$root/bionic" "$work/builtins"
mkdir "$work/scudo"
bash "$here/build-arm-scudo.sh" "$rt" "$root/bionic" "$work/scudo"
bash "$here/build-arm-ubsan-minimal.sh" "$rt" "$root/bionic" "$llvm" "$work/ubsan"
mkdir -p "$compat"
cp "$work/builtins/lib/linux/libclang_rt.builtins-arm-android.a" "$module/"
cp "$work/scudo/libclang_rt.scudo_minimal-arm-android.a" "$module/"
cp "$work/ubsan/libclang_rt.ubsan_minimal-arm-android.a" "$compat/"
shasum -a 256 "$module/"*.a "$compat/libclang_rt.ubsan_minimal-arm-android.a"
