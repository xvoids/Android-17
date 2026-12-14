#!/bin/bash
# Render the Clang version header used by the Android Q RenderScript compiler.
set -euo pipefail

[[ $# == 2 ]] || { echo "Usage: $0 VERSION_PY VERSION_INC_TEMPLATE" >&2; exit 2; }
version=$(awk -F "'" '
    /^[[:space:]]*(major|minor|patch)[[:space:]]*=/ {
        key=$1
        gsub(/[[:space:]=]/, "", key)
        if (NF != 3 || $2 !~ /^[0-9]+$/ || seen[key]++) exit 1
        values[key]=$2
    }
    END {
        if (!seen["major"] || !seen["minor"] || !seen["patch"]) exit 1
        print values["major"], values["minor"], values["patch"]
    }
' "$1")
major=${version%% *}
minor_patch=${version#* }
minor=${minor_patch%% *}
patch=${minor_patch#* }
LC_ALL=C sed -e 's/^[[:space:]]*//;s/[[:space:]]*$//' \
    -e "s/@CLANG_VERSION@/$major.$minor.$patch/g" \
    -e "s/@CLANG_VERSION_MAJOR@/$major/g" \
    -e "s/@CLANG_VERSION_MINOR@/$minor/g" \
    -e "s/@CLANG_VERSION_PATCHLEVEL@/$patch/g" \
    -e 's/@CLANG_HAS_VERSION_PATCHLEVEL@/1/g' "$2"
