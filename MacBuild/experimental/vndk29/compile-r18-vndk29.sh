#!/bin/bash
# Compile and sign VNDK 29 from prepared Q sources and native host tools.
set -euo pipefail
if [[ $# != 8 ]]; then
    echo "Usage: $0 Q_SOURCE SOONG_BUILD Q_HOST_BIN LLD AOSP AOSP_HOST_OUT ARM_RUNTIME_OUT NEW_WORK" >&2
    exit 2
fi
[[ $(uname -sm) == 'Darwin arm64' ]]
[[ ${K518_Q_SKIP_APEX:-0} == 0 || ${K518_Q_SKIP_APEX:-0} == 1 ]] || { echo 'Invalid K518_Q_SKIP_APEX' >&2; exit 2; }
here=$(cd "$(dirname "$0")" && pwd -P)
src=$(cd "$1" && pwd -P)
host=$(cd "$3" && pwd -P)
# ThinLTO bitcode is not reliably readable by a different LLVM release.
clang_version=$("$src/prebuilts/clang/host/darwin-x86/clang-r353983c1/bin/clang" --version | sed -nE '1s/.*version ([0-9]+\.[0-9]+\.[0-9]+).*/\1/p')
lld_version=$("$4" --version | sed -nE '1s/.*LLD ([0-9]+\.[0-9]+\.[0-9]+).*/\1/p')
[[ -n $clang_version && $clang_version == "$lld_version" ]] || {
    echo "Clang/LLD version mismatch: clang=${clang_version:-unknown}, lld=${lld_version:-unknown}" >&2
    exit 1
}
bash_native=/opt/homebrew/bin/bash
[[ -x $bash_native ]]
mkdir "$8"
work=$(cd "$8" && pwd -P)
mkdir "$work/tmp" "$work/helpers"
export TMPDIR="$work/tmp" TMP="$work/tmp" TEMP="$work/tmp"
out="$work/out"

native_script() {
    local source=$1 destination=$2 flags=$3
    { printf '#!%s%s\n' "$bash_native" "$flags"; tail -n +2 "$source"; } > "$destination"
    chmod 700 "$destination"
}
native_script "$src/build/soong/scripts/toc.sh" "$work/helpers/toc.sh" ' -eu'
native_script "$src/build/soong/scripts/strip.sh" "$work/helpers/strip.sh" ' -e'
for script in gen_constants.sh gen_syscalls.sh; do
    native_script "$src/external/minijail/$script" "$work/helpers/$script" ''
done
for script in gen-q-llndk-stubs.sh render-q-clang-version.sh; do
    native_script "$here/$script" "$work/helpers/$script" ''
done

"$bash_native" "$here/generate-native-vndk-graph.sh" "$src" "$2" \
    "$here/q-vndk29-blueprints.list" "$here/q-vndk29-soong.variables.json" "$out"
mkdir -p "$out/host/darwin-x86/bin"
for tool in hidl-gen aidl-cpp sbox; do
    [[ -x $host/$tool ]]
    cp "$host/$tool" "$out/host/darwin-x86/bin/$tool"
done
"$bash_native" "$here/rewrite-vndk29-ninja.sh" "$out/graph.ninja" \
    "$here/q-vndk29-ninja-warning-overrides.tsv" "$4" \
    "$work/helpers/toc.sh" "$work/helpers/strip.sh" \
    "$work/helpers/gen_constants.sh" "$work/helpers/gen_syscalls.sh" "$out/native.ninja" \
    "$work/helpers/gen-q-llndk-stubs.sh" "$work/helpers/render-q-clang-version.sh"
"$bash_native" "$here/build-vndk29-targets.sh" "$here/q-vndk29-build-targets.tsv" \
    "$src" "$out" "$out/native.ninja"
case ${K518_Q_SKIP_APEX:-0} in
    0) "$bash_native" "$here/build-r18-vndk29-apex.sh" "$5" "$6" "$out" "$7" "$work/com.android.vndk.v29.apex" ;;
    1) echo 'Q_VNDK_TARGETS_READY' ;;
    *) echo 'Invalid K518_Q_SKIP_APEX' >&2; exit 2 ;;
esac
