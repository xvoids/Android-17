#!/bin/bash
# Build the ARMv7 shared libraries used by the K518 VNDK 29 APEX.
set -euo pipefail

if [[ $# != 4 && ( $# != 5 || $5 != --dry-run ) ]]; then
    echo "Usage: $0 MANIFEST SOURCE_ROOT SOONG_OUT GRAPH [--dry-run]" >&2
    exit 2
fi
manifest=$(realpath "$1")
source_root=$(cd "$2" && pwd -P)
out=$(cd "$3" && pwd -P)
graph=$(realpath "$4")
targets=$(
    awk -F '\t' -v out="$out" '
        NR == 1 {
            if ($0 != "library\toutput_relative_to_soong\tproducer") exit 1
            next
        }
        NF != 3 || $1 !~ /^[A-Za-z0-9_+.@-]+\.so$/ || seen[$1]++ { exit 1 }
        $3 == "compiler-rt" && $2 == "" { runtimes++; next }
        $3 == "soong" && $2 ~ /^\.intermediates\/[A-Za-z0-9_+.@\/-]+$/ &&
            $2 !~ /(^|\/)\.\.(\/|$)/ {
            n = split($2, components, "/")
            if (components[n] != $1) exit 1
            print out "/" $2
            libraries++
            next
        }
        { exit 1 }
        END { if (libraries != 248 || runtimes != 3) exit 1 }
    ' "$manifest"
)
args=(-f "$graph")
if [[ ${5:-} == --dry-run ]]; then args+=(-n); fi
# Bash 3.2 can fall back to /tmp for here-strings under deep paths.
# Split only on newlines, with pathname expansion disabled.
IFS=$'\n'
set -f
set -- $targets
[[ $# == 248 ]] || { echo "Expected 248 explicit VNDK targets, got $#" >&2; exit 1; }
args+=("$@")
cd "$source_root"
exec "${NINJA:-ninja}" "${args[@]}"
