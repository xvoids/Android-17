#!/bin/bash
# Build the Q graph's host tools, target libraries and signed APEX from prepared Q inputs.
set -euo pipefail
[[ $# == 12 ]] || { echo "Usage: $0 Q_SOURCE Q_BARE LLVM_PREFIX GO BISON BISON_DATA OPENSSL LLD AOSP AOSP_HOST_OUT ARM_RUNTIME_OUT NEW_WORK" >&2; exit 2; }
here=$(cd "$(dirname "$0")" && pwd -P)
qsource=$(cd "$1" && pwd -P)
repos=$(cd "$2" && pwd -P)
llvm=$(cd "$3" && pwd -P)
go=$(cd "$(dirname "$4")" && pwd -P)/$(basename "$4")
[[ -x $go ]]
mkdir "${12}"
work=$(cd "${12}" && pwd -P)
mkdir "$work/tmp"
export TMPDIR="$work/tmp" TMP="$work/tmp" TEMP="$work/tmp" PATH="$(dirname "$go"):/usr/bin:/bin:/usr/sbin:/sbin:$PATH"
export K518_HIDL_REPO="$repos/system/tools/hidl"
bash "$here/build-q-soong.sh" "$repos/build/soong" "$repos/build/blueprint" "$repos/external/golang-protobuf" "$repos/art" "$work/soong" "$qsource"
bash "$here/build-q-host-tools-from-bare.sh" "$repos" "$qsource" "$7" "$5" "$go" "$6" "$work/host"
bash "$here/build-q-versioner.sh" "$qsource/bionic" "$qsource/system/core" "$llvm" "$work/versioner"
export K518_Q_VERSIONER="$work/versioner/versioner"
bash "$here/compile-r18-vndk29.sh" "$qsource" "$work/soong/soong_build" "$work/host" "$8" "$9" "${10}" "${11}" "$work/target"
if [[ ${K518_Q_SKIP_APEX:-0} == 0 ]]; then
    cp "$work/target/com.android.vndk.v29.apex" "$work/com.android.vndk.v29.apex"
    shasum -a 256 "$work/com.android.vndk.v29.apex"
fi
