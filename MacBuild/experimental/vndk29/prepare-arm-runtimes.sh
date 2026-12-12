#!/bin/bash
# Add the ARM compiler runtimes to an Android Q source tree used by K518.
set -euo pipefail
[[ $# == 2 ]] || { echo "usage: bash $0 Q_SOURCE_ROOT LLVM_COMPILER_RT" >&2; exit 2; }
root=$(cd "$1" && pwd -P)
llvm_rt=$(cd "$2" && pwd -P)
scripts=$(cd "$(dirname "$0")" && pwd -P)
dest="$root/k518-runtime-arm"
[[ ! -e "$dest" && ! -L "$dest" ]] || { echo "$dest already exists" >&2; exit 1; }
work=$(mktemp -d "$root/.k518-arm-runtime.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
export TMPDIR="$work"
bash "$scripts/build-arm-builtins.sh" "$root/external/compiler-rt" "$root/bionic" "$work/builtins"
mkdir "$work/scudo" "$work/module"
bash "$scripts/build-arm-scudo.sh" "$llvm_rt" "$root/bionic" "$work/scudo"
cp "$work/builtins/lib/linux/libclang_rt.builtins-arm-android.a" "$work/scudo/libclang_rt.scudo_minimal-arm-android.a" "$scripts/k518-runtime-arm/Android.bp" "$work/module/"
mv "$work/module" "$dest"
