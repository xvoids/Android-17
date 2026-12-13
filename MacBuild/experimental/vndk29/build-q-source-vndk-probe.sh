#!/bin/bash
# Diagnostic source Q VNDK pipeline. Not validated for installation on TEST.
set -euo pipefail
[[ $# == 9 ]] || { echo "Usage: $0 PREPARED_Q GCC_SOURCE LLVM_PREFIX NDK LLD AOSP AOSP_HOST_OUT OPENSSL NEW_OUTPUT" >&2; exit 2; }
here=$(cd "$(dirname "$0")" && pwd -P)
prep=$(cd "$1" && pwd -P)
gcc=$(cd "$2" && pwd -P)
llvm=$(cd "$3" && pwd -P)
ndk=$(cd "$4" && pwd -P)
ld=$(cd "$(dirname "$5")" && pwd -P)/$(basename "$5")
aosp=$(cd "$6" && pwd -P)
host=$(cd "$7" && pwd -P)
ssl=$(cd "$8" && pwd -P)
mkdir "$9"
out=$(cd "$9" && pwd -P)
work=$(mktemp -d "$out/.q-source-vndk.XXXXXXXX")
cleanup() {
    rc=$?
    trap - EXIT
    if (( rc == 0 )); then rm -rf -- "$work"; else echo "Diagnostic work retained: $work" >&2; fi
    exit "$rc"
}
trap cleanup EXIT
mkdir "$work/tmp"
export TMPDIR="$work/tmp" TMP="$work/tmp" TEMP="$work/tmp"
"$llvm/bin/llvm-ar" qc "$work/empty.a"
export K518_Q_LIBGCC_ARCHIVE="$prep/q/k518-runtime-arm/libclang_rt.builtins-arm-android.a" K518_Q_LIBATOMIC_ARCHIVE="$work/empty.a"
export K518_Q_SKIP_APEX=1
bash "$here/compile-r18-vndk29-from-q-sources.sh" "$prep/q" "$prep/q-host" "$llvm" "$aosp/prebuilts/go/darwin-x86/bin/go" \
    "$prep/q/prebuilts/build-tools/darwin-x86/bin/bison" "$prep/q/prebuilts/build-tools/common/bison" "$ssl" "$ld" "$aosp" "$host" "$work" "$work/targets"
unset K518_Q_SKIP_APEX
bash "$here/build-q-shared-runtimes-probe.sh" "$prep/q" "$prep/compiler-rt" "$gcc" "$llvm" "$ndk" "$ld" "$work/targets/target/out" "$work/shared"
bash "$here/build-r18-vndk29-apex.sh" "$aosp" "$host" "$work/targets/target/out" "$work/shared/payload" "$work/com.android.vndk.v29.apex"
mv "$work/com.android.vndk.v29.apex" "$out/com.android.vndk.v29.apex"
shasum -a 256 "$out/com.android.vndk.v29.apex"
