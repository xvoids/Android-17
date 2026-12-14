#!/bin/bash
# Add the board-specific Blueprint inputs to a newly fetched Q target tree.
set -euo pipefail
[[ $# == 1 ]] || { echo "Usage: $0 Q_SOURCE_ROOT" >&2; exit 2; }
here=$(cd "$(dirname "$0")" && pwd -P)
root=$(cd "$1" && pwd -P)
[[ -d $root/build/soong/.git && -d $root/bionic/.git ]]
files=(Android.bp probe.c k518-hidl-host/Android.bp k518-vndk-graph-defaults/Android.bp k518-runtime-arm/Android.bp)
while IFS= read -r path; do
    case "$path" in
        */K518.*.bp) files+=("$path") ;;
    esac
done < "$here/q-vndk29-blueprints.list"
for path in "${files[@]}"; do
    [[ ! -e $root/$path && ! -L $root/$path && ! -L $root/$(dirname "$path") ]] ||
        { echo "Refusing to overwrite Q graph input: $path" >&2; exit 1; }
done
for path in "${files[@]}"; do
    source="$here/q-graph-overlay/$path"
    if [[ $path == k518-runtime-arm/Android.bp ]]; then source="$here/$path"; fi
    mkdir -p "$root/$(dirname "$path")"
    cp "$source" "$root/$path"
done
