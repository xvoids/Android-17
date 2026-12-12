#!/bin/bash
# Stage the VNDK 29 ARMv7 libraries with the native APEX manifest tool.
set -euo pipefail

[[ $# == 4 || $# == 6 ]] || { echo "Usage: $0 METADATA LIBRARIES CONV_APEX_MANIFEST OUTPUT [TARGETS COMPILER_RT]" >&2; exit 2; }
metadata=$1
libraries=$2
converter=$(realpath "$3")
output=$4
[[ ! -e $output && ! -L $output ]]
work=$(mktemp -d "$(dirname "$output")/.vndk29-stage.XXXXXXXX")
trap 'find "$work" -depth -delete' EXIT
mkdir -p "$work/payload/"{lib,etc}
jq -er '.library_files | select(length == 251 and (unique | length) == 251) | .[] |
    if test("^[a-zA-Z0-9_+.@-]+\\.so$") then . else error("Invalid library name") end' "$metadata" > "$work/libraries"
if (( $# == 6 )); then
    awk -F '\t' 'NR == 1 {if ($0 != "library\toutput_relative_to_soong\tproducer") exit 1; next}
        NF != 3 || $0 ~ /[|\r]/ || seen[$1]++ {exit 1}
        {print $1 "|" $2 "|" $3}
        END {if (NR != 252) exit 1}' "$5" > "$work/targets"
    cut -d '|' -f 1 "$work/targets" | LC_ALL=C sort > "$work/target-names"
    LC_ALL=C sort "$work/libraries" > "$work/metadata-names"
    cmp "$work/target-names" "$work/metadata-names"
else
    sed 's/$/||flat/' "$work/libraries" > "$work/targets"
fi
while IFS='|' read -r name relative producer; do
    case "$producer" in
        flat) [[ $# == 4 ]]; library="$libraries/$name" ;;
        compiler-rt) [[ -z $relative ]]; library="$6/$name" ;;
        soong)
            [[ $relative == .intermediates/* && ${relative##*/} == "$name" && "/$relative/" != *'/../'* ]]
            library="$libraries/$relative"
            ;;
        *) echo "Unexpected producer for $name: $producer" >&2; exit 1 ;;
    esac
    [[ $(od -An -tx1 -N6 "$library" | tr -d '[:space:]') == 7f454c460101 &&
       $(od -An -tx1 -j16 -N4 "$library" | tr -d '[:space:]') == 03002800 ]] || {
        echo "Expected an ARM ELF32 shared library: $library" >&2; exit 1;
    }
    cp "$library" "$work/payload/lib/$name"
done < "$work/targets"
jq -er '.lists | keys[] | if test("^(llndk|vndk(core|private|product|sp))\\.libraries\\.29\\.txt$") then . else error("Invalid list name") end' "$metadata" > "$work/lists"
while IFS= read -r name; do
    jq -ej --arg name "$name" '.lists[$name] | strings' "$metadata" > "$work/payload/etc/$name"
done < "$work/lists"
jq -e '.manifest' "$metadata" > "$work/manifest.json"
"$converter" proto "$work/manifest.json" -o "$work/payload/apex_manifest.pb"
mv -n "$work/payload" "$output"
[[ ! -d $work/payload ]]
