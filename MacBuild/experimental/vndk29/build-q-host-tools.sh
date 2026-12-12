#!/bin/bash
# Bootstrap the Android Q VNDK host generators for native macOS ARM64.
set -euo pipefail
[[ $# == 8 ]] || { echo "usage: $0 HIDL_SOURCE AIDL_SOURCE SYSTEM_CORE SOONG_GIT OPENSSL_PREFIX BISON GO NEW_OUTPUT" >&2; exit 2; }
here=$(cd "$(dirname "$0")" && pwd -P)
mkdir "$8"
out=$(cd "$8" && pwd -P)
work=$(mktemp -d "$out/.host-build.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
bash "$here/build-q-hidl-gen.sh" "$1" "$3" "$5" "$6" "$work/hidl"
bash "$here/build-q-aidl-cpp.sh" "$2" "$3" "$6" "$work/aidl"
bash "$here/build-q-sbox.sh" "$4" "$7" "$work/sbox"
for tool in hidl-gen aidl-cpp sbox; do
    case $tool in hidl-gen) from=hidl;; aidl-cpp) from=aidl;; sbox) from=sbox;; esac
    lipo -verify_arch arm64 "$work/$from/$tool"
    mv "$work/$from/$tool" "$out/$tool"
done
