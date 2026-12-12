#!/bin/bash
# Generate the isolated API 29 C/C++ dependency graph for the K518 ARM vendor ABI.
set -euo pipefail
[[ $# == 5 ]] || { echo "usage: $0 SOURCE_ROOT SOONG_BUILD BLUEPRINT_LIST SOONG_VARIABLES NEW_OUTPUT" >&2; exit 2; }
src=$(cd "$1" && pwd -P)
generator=$(cd "$(dirname "$2")" && pwd -P)/$(basename "$2")
list=$(cd "$(dirname "$3")" && pwd -P)/$(basename "$3")
[[ -x $generator && -s $list && -s $4 ]]
mkdir "$5"
out=$(cd "$5" && pwd -P)
jq -e 'select(.HostArch == "arm64" and .DeviceArch == "arm" and .Platform_vndk_version == "29" and .Allow_missing_dependencies != true) | .Pdk=true' "$4" > "$out/soong.variables"
# Soong resolves output-local files relative to its executable.
cp "$generator" "$out/soong_build"
cd "$src"
# This invocation has no Java outputs. Scope the Java-only flag to this generator.
UNSAFE_DISABLE_HIDDENAPI_FLAGS=true "$out/soong_build" -l "$list" -b "$out" -o "$out/graph.ninja" Android.bp
ninja -f "$out/graph.ninja" -t targets all > "$out/targets.txt"
grep -q '/android_arm_armv7-a-neon_vendor_shared/libc++.so:' "$out/targets.txt"
