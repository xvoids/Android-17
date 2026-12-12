#!/bin/bash
# Fetch and prepare the Q graph and static ARM runtimes for the K518 VNDK.
set -euo pipefail
[[ $# == 3 ]] || { echo "Usage: $0 ANDROID17_SOURCE LLVM_PREFIX NEW_WORK" >&2; exit 2; }
here=$(cd "$(dirname "$0")" && pwd -P)
aosp=$(cd "$1" && pwd -P)
llvm=$(cd "$2" && pwd -P)
mkdir "$3"
work=$(cd "$3" && pwd -P)
mkdir "$work/tmp"
export TMPDIR="$work/tmp" TMP="$work/tmp" TEMP="$work/tmp"
echo '[1/6] Downloading Android Q target sources'
bash "$here/fetch-q-vndk29-targets.sh" "$work/q"
echo '[2/6] Downloading Android Q host generator sources'
bash "$here/fetch-q-soong-sources.sh" "$work/q-host"
echo '[3/6] Applying K518 source and graph changes'
bash "$here/stage-q-vndk29-blueprints.sh" "$work/q"
bash "$here/apply-q-vndk29-target-port.sh" "$work/q"
bash "$here/fetch-q-fs-config.sh" "$work/q"
echo '[4/6] Preparing native Q graph tools'
bash "$here/stage-q-native-tools.sh" "$work/q" "$aosp" "$llvm"
echo '[5/6] Downloading compiler-rt sources'
bash "$here/fetch-q-compiler-rt.sh" "$work/compiler-rt"
echo '[6/6] Building ARM static runtimes'
bash "$here/build-q-static-runtimes.sh" "$work/q" "$work/compiler-rt" "$llvm/bin"
echo 'Q_VNDK_SOURCES_READY'
