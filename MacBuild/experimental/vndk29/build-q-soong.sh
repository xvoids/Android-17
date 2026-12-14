#!/bin/bash
# Build the Q graph generator from the checked-out AOSP repositories.
set -euo pipefail
[[ $# == 5 || $# == 6 ]] || { echo "usage: bash $0 SOONG BLUEPRINT GOLANG_PROTOBUF ART NEW_OUTPUT [Q_SOURCE]" >&2; exit 2; }
script_dir=$(cd "$(dirname "$0")" && pwd -P)
q_source=${6:-}
if [[ -n $q_source ]]; then q_source=$(cd "$q_source" && pwd -P); fi
mkdir "$5"
out=$(cd "$5" && pwd -P)
work=$(mktemp -d "$out/.bootstrap.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/tmp"
export TMPDIR="$work/tmp" GOPATH="$work/gopath" GOCACHE="$work/cache" GOMODCACHE="$work/modcache" GOWORK=off GOTOOLCHAIN=local GOFLAGS= GOENV=off GOTELEMETRY=off GOPROXY=https://proxy.golang.org GOSUMDB=sum.golang.org
for name in soong blueprint protobuf; do
    mkdir "$work/$name"
    git -C "$1" archive HEAD | tar -xf - -C "$work/$name"
    shift
done
mkdir "$work/soong/art"
git -C "$1" archive HEAD build/art.go build/codegen.go build/makevars.go | tar --strip-components=1 -xf - -C "$work/soong/art"
(cd "$work/blueprint" && git apply "$script_dir/blueprint-native-bootstrap.patch")
cd "$work/soong"
if [[ -n $q_source ]]; then
    for plugin in hidl llvm clang; do mkdir "$plugin"; done
    hidl_repo=${K518_HIDL_REPO:-$q_source/system/tools/hidl}
    git -C "$hidl_repo" archive HEAD build | tar --strip-components=1 -xf - -C hidl
    for plugin in llvm clang; do
        git -C "$q_source/external/$plugin" archive HEAD soong | tar --strip-components=1 -xf - -C "$plugin"
    done
fi
git apply "$script_dir/q-darwin-sdk.patch"
git apply "$script_dir/q-darwin-arm64.patch"
{
    echo 'package main'
    echo 'import ('
    awk '/pkgPath:/ {split($0, parts, "\""); pkg=parts[2]} /pluginFor: \["soong_build"\]/ {print "_ \"" pkg "\""}' Android.bp
    echo '_ "android/soong/art"'
    if [[ -n $q_source ]]; then
        for plugin in hidl llvm clang; do printf '_ "android/soong/%s"\n' "$plugin"; done
    fi
    echo ')'
} > cmd/soong_build/k518_plugins.go
go mod edit -replace=github.com/golang/protobuf@v0.0.0=../protobuf
go build -mod=mod -gcflags='all=-l' -o "$work/soong_build" ./cmd/soong_build
"$work/soong_build" -h > "$work/help.log" 2>&1
mv "$work/soong_build" "$out/"
