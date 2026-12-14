#!/bin/bash
# Restore tracked source paths named by Q Soong's missing-path diagnostics.
set -euo pipefail
helper=$(cd "$(dirname "$0")" && pwd -P)/hydrate-q-source.sh
log=$(cd "$(dirname "$2")" && pwd -P)/$(basename "$2")
cd "$1"
work=$(mktemp -d .q-diagnostics.XXXXXXXX)
trap 'rm -rf -- "$work"' EXIT
sed -nE 's/.*path "([^"]+)" does not exist.*/\1/p' "$log" | LC_ALL=C sort -u > "$work/paths"
[[ -s $work/paths ]] || { echo "No missing source paths in $log" >&2; exit 1; }
while IFS= read -r path; do
    case "/$path/" in *//*|*/../*|*/./*|*/.git/*|*$'\t'*) echo "Invalid source path: $path" >&2; exit 1;; esac
    repo=$path
    while [[ ! -e $repo/.git && $repo == */* ]]; do repo=${repo%/*}; done
    [[ -e $repo/.git && $repo != "$path" ]] || { echo "No checkout for $path" >&2; exit 1; }
    printf '%s\t%s\n' "$repo" "${path#"$repo"/}"
done < "$work/paths" > "$work/groups"
cut -f1 "$work/groups" | LC_ALL=C sort -u > "$work/repos"
while IFS= read -r repo; do
    paths=()
    while IFS=$'\t' read -r dir relative; do
        if [[ $repo == "$dir" ]]; then paths+=("$relative"); fi
    done < "$work/groups"
    bash "$helper" "$repo" "${paths[@]}"
done < "$work/repos"
while IFS= read -r path; do
    [[ -e $path ]] || { echo "Still missing: $path" >&2; exit 1; }
done < "$work/paths"
