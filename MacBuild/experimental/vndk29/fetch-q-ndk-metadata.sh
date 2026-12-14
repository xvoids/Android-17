#!/bin/bash
# Soong resolves NDK-only variants even though K518 does not link them.
set -euo pipefail
[[ $# == 2 && $1 == */prebuilts/ndk && $2 =~ ^[0-9a-f]{40}$ ]]
cd "$1"
git config remote.origin.promisor true
git config remote.origin.partialclonefilter blob:none
git config core.sparseCheckout true
cat > .git/info/sparse-checkout <<'PATHS'
/*.bp
/current
/r18/sources/android/
/r18/sources/cxx-stl/system/include/
/r18/sources/cxx-stl/llvm-libc++/include/
/r18/sources/cxx-stl/llvm-libc++abi/include/
PATHS
git fetch --no-tags --depth=1 --filter=blob:none origin "$2"
git checkout -q --detach FETCH_HEAD
[[ $(git rev-parse HEAD) == "$2" && $(readlink current) == r18 ]]
# Recreate only the directories checked by Soong for unselected ARM variants.
git ls-tree -rd --name-only HEAD r18/platforms r18/sources/cxx-stl/llvm-libc++/libs |
    grep -E '/arch-arm/|/armeabi-v7a' |
    while read -r dir; do mkdir -p "$dir"; done
[[ -s Android.bp && -s stl.bp && ! -e r16 ]]
[[ -z $(find r18 -type f \( -name '*.a' -o -name '*.so' -o -name '*.o' \) -print -quit) ]]
