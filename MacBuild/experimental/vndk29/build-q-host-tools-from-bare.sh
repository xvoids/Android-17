#!/bin/bash
# Materialize the Q generator sources from fetched Git objects and build locally.
set -euo pipefail
[[ $# == 7 ]] || { echo "Usage: $0 Q_BARE_REPOS Q_SOURCE OPENSSL_PREFIX BISON GO BISON_DATA NEW_OUTPUT" >&2; exit 2; }
here=$(cd "$(dirname "$0")" && pwd -P)
repos=$(cd "$1" && pwd -P)
qsource=$(cd "$2" && pwd -P)
bison_data=$(cd "$6" && pwd -P)
[[ -f "$bison_data/m4sugar/m4sugar.m4" && -d "$qsource/system/core/base" ]]
mkdir "$7"
out=$(cd "$7" && pwd -P)
work=$(mktemp -d "$out/.q-host-sources.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/hidl" "$work/aidl"
for project in system/tools/hidl system/tools/aidl; do
    git -C "$repos/$project" rev-parse --verify HEAD >/dev/null
    git -C "$repos/$project" archive HEAD | tar -xf - -C "$work/${project##*/}"
done
export BISON_PKGDATADIR="$bison_data"
bash "$here/build-q-host-tools.sh" "$work/hidl" "$work/aidl" "$qsource/system/core" "$repos/build/soong" "$3" "$4" "$5" "$work/result"
for tool in hidl-gen aidl-cpp sbox; do mv "$work/result/$tool" "$out/$tool"; done
