#!/bin/bash
set -euo pipefail
[[ $# == 1 ]] || { echo "Usage: $0 Q_SOURCE_ROOT" >&2; exit 2; }
here=$(cd "$(dirname "$0")" && pwd -P)
root=$(cd "$1" && pwd -P)
port="$here/q-target-port"
projects=(build/blueprint build/soong external/libevent frameworks/native hardware/interfaces system/core system/libhidl)
apply_port() {
    local project
    for project in "${projects[@]}"; do
        git -C "$root/$project" apply "$@" "$port/${project//\//_}.patch"
    done
    git -C "$root/bionic" apply "$@" "$here/bionic-version-script.patch"
    git -C "$root/external/protobuf" apply "$@" "$port/external_protobuf_blueprint.patch"
    git -C "$root/external/llvm" apply "$@" "$port/external_llvm_regex.patch"
    git -C "$root/external/eigen" apply "$@" "$here/q-eigen-transpose-clang22.patch"
    git -C "$root/external/libpng" apply -p2 "$@" "$here/q-libpng-pointer-alignment.patch"
    git -C "$root/system/keymaster" apply -p2 "$@" "$here/q-keymaster-clang22.patch"
    git -C "$root/frameworks/av" apply "$@" "$port/frameworks_av_xmlparser_cpp.patch"
    for patch in frameworks_av_ndk.patch frameworks_av_xmlparser.patch; do
        git -C "$root/frameworks/av" apply "$@" "$port/$patch"
    done
    git -C "$root/frameworks/compile/libbcc" apply "$@" "$port/frameworks_libbcc_bcinfo.patch"
    for patch in frameworks_rs_blueprint.patch frameworks_rs_cpu.patch; do
        git -C "$root/frameworks/rs" apply "$@" "$port/$patch"
    done
}
arch_file="$root/build/soong/cc/config/arm64_darwin_host.go"
if [[ ${K518_VERIFY_Q_SOURCE_PORT:-0} == 1 ]]; then
    apply_port --reverse --check
    cmp "$port/arm64_darwin_host.go" "$arch_file"
else
    [[ ! -e $arch_file && ! -L $arch_file ]]
    apply_port --check
    apply_port
    cp "$port/arm64_darwin_host.go" "$arch_file"
fi
