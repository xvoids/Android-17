#!/bin/bash
# Fetch the Android Q build tool referenced by Bionic.
set -euo pipefail
[[ $# == 1 ]] || { echo "Usage: $0 Q_SOURCE_ROOT" >&2; exit 2; }
root=$(cd "$1" && pwd -P)
target="$root/build/tools/fs_config/fs_config_generator.py"
[[ ! -e $target && ! -L $target ]]
work=$(mktemp -d "$root/.q-build-tool.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
export TMPDIR="$work"
git init -q "$work/repo"
git -C "$work/repo" remote add origin https://android.googlesource.com/platform/build
git -C "$work/repo" fetch -q --no-tags --depth=1 origin 9de0cb59f371c77166d2f9c292e12a9b4d8a76fc
[[ $(git -C "$work/repo" rev-parse FETCH_HEAD) == 9de0cb59f371c77166d2f9c292e12a9b4d8a76fc ]]
git -C "$work/repo" show FETCH_HEAD:tools/fs_config/fs_config_generator.py > "$work/fs_config_generator.py"
printf '%s\n' 'b7b0fa30781e54d3b4ea630d967680bde6a60f7606561d056bcd817a8f6136ec  fs_config_generator.py' |
    (cd "$work" && shasum -a 256 -c)
mkdir -p "$(dirname "$target")"
cp "$work/fs_config_generator.py" "$target"
