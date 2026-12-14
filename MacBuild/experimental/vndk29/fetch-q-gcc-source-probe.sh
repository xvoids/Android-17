#!/bin/bash
# Fetch a sparse GCC 4.9 source tree for the ARM runtime experiment.
set -euo pipefail
[[ $# == 1 ]] || { echo "Usage: $0 NEW_SOURCE_ROOT" >&2; exit 2; }
revision=7fc85b5c7cbbab59b0dbae07441a2d02f0c527ee
mkdir "$1"
root=$(cd "$1" && pwd -P)
git -C "$root" init -q
git -C "$root" remote add origin https://android.googlesource.com/toolchain/gcc
git -C "$root" config core.sparseCheckout true
printf '/gcc-4.9/libgcc/\n/gcc-4.9/libatomic/\n/gcc-4.9/include/\n' > "$root/.git/info/sparse-checkout"
git -C "$root" fetch --progress --no-tags --depth=1 --filter=blob:none origin "$revision"
git -C "$root" checkout -q --detach FETCH_HEAD
[[ $(git -C "$root" rev-parse HEAD) == "$revision" ]]
