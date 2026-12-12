#!/bin/bash
# Fetch the upstream repositories for the Android Q VNDK target graph.
set -euo pipefail
[[ $# == 1 ]] || { echo "Usage: $0 NEW_SOURCE_ROOT" >&2; exit 2; }
here=$(cd "$(dirname "$0")" && pwd -P)
manifest="$here/q-vndk29-target-repositories.tsv"
awk -F '\t' '
    NR == 1 { if ($0 != "aosp_path\tupstream_url\tcommit") exit 1; next }
    NF != 3 || $1 !~ /^[A-Za-z0-9_][A-Za-z0-9_\/.-]*$/ ||
        $1 ~ /(^|\/)\.+(\/|$)|\/\// || $1 ~ /\/$/ || seen[$1]++ ||
        $2 !~ /^https:\/\/android.googlesource.com\/platform\/[A-Za-z0-9_\/.+-]+$/ ||
        length($3) != 40 || $3 !~ /^[0-9a-f]+$/ { exit 1 }
    END { if (NR < 2) exit 1 }
' "$manifest"
mkdir "$1"
root=$(cd "$1" && pwd -P)
mkdir "$root/.fetch-tmp"
export TMPDIR="$root/.fetch-tmp" TMP="$root/.fetch-tmp" TEMP="$root/.fetch-tmp"
trap 'rmdir "$root/.fetch-tmp"' EXIT
total=$(awk 'END {print NR - 1}' "$manifest")
index=0
{
    read -r header
    while IFS=$'\t' read -r path upstream revision; do
        index=$((index+1))
        printf '[%s/%s] %s\n' "$index" "$total" "$path"
        directory="$root/$path"
        mkdir -p "$directory"
        git -C "$directory" init -q
        git -C "$directory" remote add origin "$upstream"
        git -C "$directory" fetch --no-tags --depth=1 origin "$revision"
        git -C "$directory" checkout -q --detach FETCH_HEAD
        [[ $(git -C "$directory" rev-parse HEAD) == "$revision" ]]
    done
} < "$manifest"
