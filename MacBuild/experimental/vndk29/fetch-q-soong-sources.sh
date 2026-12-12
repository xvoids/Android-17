#!/bin/bash
# Fetch the Android Q sources needed for the native Soong generator.
set -euo pipefail
[[ $# == 1 ]] || { echo "Usage: $0 NEW_SOURCE_ROOT" >&2; exit 2; }
mkdir "$1"
root=$(cd "$1" && pwd -P)
mkdir "$root/tmp"
export TMPDIR="$root/tmp" TMP="$root/tmp" TEMP="$root/tmp"
fetch() {
    local path=$1 project=$2 revision=$3
    mkdir -p "$root/$path"
    git -C "$root/$path" init --bare -q
    git -C "$root/$path" remote add origin "https://android.googlesource.com/platform/$project"
    git -C "$root/$path" fetch --no-tags --depth=1 origin "$revision"
    git -C "$root/$path" update-ref --no-deref HEAD FETCH_HEAD
    [[ $(git -C "$root/$path" rev-parse HEAD) == "$revision" ]]
}
fetch build/soong build/soong 2f1a080157c2bb0fa945ed947bdec127bb02bdf5
fetch build/blueprint build/blueprint e3db6073ea2d6db3b08b74030faefc0a3f5e65e1
fetch external/golang-protobuf external/golang-protobuf e5f96040f99593a411ae059fd3862434ae07e5a6
fetch art art 78cdec1c2e04ea26bc4954158b59082f65a18cff
fetch system/tools/hidl system/tools/hidl b741cac04c46e697f8f38d8e0562a2ef9472fa6f
fetch external/llvm external/llvm da63229963f9c9f0ae304e25b2d7626804692137
fetch external/clang external/clang 15de91adf9620bdd48369ef8bb90ade214ba187c
fetch system/tools/aidl system/tools/aidl 39054a60696b2994efe5788eef5f208736994de0
