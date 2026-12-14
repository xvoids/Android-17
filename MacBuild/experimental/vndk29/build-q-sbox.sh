#!/bin/bash
# Build Android Q sbox from its Soong repository without network access.
set -euo pipefail
[[ $# == 3 ]] || { echo "usage: $0 SOONG_GIT_REPOSITORY GO_BINARY NEW_OUTPUT" >&2; exit 2; }
repo=$(cd "$1" && pwd -P)
go=$(cd "$(dirname "$2")" && pwd -P)/$(basename "$2")
mkdir "$3"
out=$(cd "$3" && pwd -P)
work=$(mktemp -d "$out/.compile.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/src" "$work/cache" "$work/tmp" "$work/gopath" "$work/sandbox" "$work/output"
git -C "$repo" archive HEAD cmd/sbox makedeps androidmk/parser | tar -xf - -C "$work/src"
printf 'module android/soong\n\ngo 1.18\n' > "$work/src/go.mod"
cd "$work/src"
TMPDIR="$work/tmp" GOCACHE="$work/cache" GOPATH="$work/gopath" GOPROXY=off "$go" build -o "$work/sbox" ./cmd/sbox
lipo -verify_arch arm64 "$work/sbox"
"$work/sbox" --sandbox-path "$work/sandbox" --output-root "$work/output" -c 'printf hello > __SBOX_OUT_DIR__/result' '__SBOX_OUT_DIR__/result'
[[ $(cat "$work/output/result") == hello ]]
mv "$work/sbox" "$out/sbox"
