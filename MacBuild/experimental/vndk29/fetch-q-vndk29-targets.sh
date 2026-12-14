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
trap 'rm -f -- "$root/.fetch-tmp/jobs"; rmdir "$root/.fetch-tmp"' EXIT
total=$(awk 'END {print NR - 1}' "$manifest")
jobs=${K518_Q_FETCH_JOBS:-6}
[[ $jobs =~ ^[1-9][0-9]?$ ]] || { echo 'Invalid K518_Q_FETCH_JOBS' >&2; exit 2; }
# xargs splits on whitespace. The validated manifest contains only safe tokens.
# Reject nested checkouts before concurrent writes to the same subtree.
awk -F '\t' 'NR>1 {
    for (p in seen) if (index($1,p"/")==1 || index(p,$1"/")==1) exit 1
    seen[$1]=1
    print NR-1, $1, $2, $3
}' "$manifest" > "$root/.fetch-tmp/jobs"
xargs -P "$jobs" -n 4 /bin/bash -eu -c '
    root=$1 total=$2 here=$3 index=$4 path=$5 upstream=$6 revision=$7
    directory="$root/$path"
    printf "[%s/%s] %s\n" "$index" "$total" "$path"
    mkdir -p "$directory"
    git -C "$directory" init -q
    git -C "$directory" remote add origin "$upstream"
    if [[ $path == prebuilts/ndk ]]; then
        exec /bin/bash "$here/fetch-q-ndk-metadata.sh" "$directory" "$revision"
    fi
    for attempt in 1 2 3; do
        if git -C "$directory" fetch --no-tags --depth=1 origin "$revision"; then break; fi
        if ((attempt == 3)); then echo "Fetch failed: $path" >&2; exit 255; fi
        sleep "$attempt"
    done
    git -C "$directory" checkout -q --detach FETCH_HEAD
    [[ $(git -C "$directory" rev-parse HEAD) == "$revision" ]]
' fetch-q "$root" "$total" "$here" < "$root/.fetch-tmp/jobs"
