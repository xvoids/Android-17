#!/bin/bash
# Fetch the compiler-rt source revision used by the Q ARM runtime recipes.
set -euo pipefail
[[ $# == 1 ]] || { echo "Usage: $0 NEW_SOURCE_ROOT" >&2; exit 2; }
revision=339339a0401a5c13211e93775ab9364e5c5aad24
mkdir "$1"
root=$(cd "$1" && pwd -P)
git -C "$root" init -q
git -C "$root" remote add origin https://android.googlesource.com/toolchain/compiler-rt
git -C "$root" fetch --progress --no-tags --depth=1 origin "$revision"
git -C "$root" checkout -q --detach FETCH_HEAD
[[ $(git -C "$root" rev-parse HEAD) == "$revision" ]]
