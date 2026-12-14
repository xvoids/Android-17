#!/bin/bash
# Build the Android Q C++ AIDL generator natively on Apple Silicon.
set -euo pipefail
[[ $# == 4 ]] || { echo "usage: $0 AIDL_SOURCE SYSTEM_CORE BISON NEW_OUTPUT" >&2; exit 2; }
src=$(cd "$1" && pwd -P)
core=$(cd "$2" && pwd -P)
bison=$(cd "$(dirname "$3")" && pwd -P)/$(basename "$3")
mkdir "$4"
out=$(cd "$4" && pwd -P)
work=$(mktemp -d "$out/.compile.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
cd "$work"
mkdir tmp
export TMPDIR="$PWD/tmp"
sed -e '/^%pure-parser$/d' -e 's/^%error-verbose$/%define parse.error verbose/' \
    -E -e 's/(= )(l\.(begin|end)\.(line|column)),/\1static_cast<unsigned>(\2),/' \
    "$src/aidl_language_y.yy" > aidl.yy
"$bison" --defines=aidl_language_y.h -o aidl_language_y.cpp aidl.yy
awk '{print} /^#include "aidl_language_y.h"$/ {print "#define YYSTYPE yy::parser::semantic_type";print "#define YYLTYPE yy::parser::location_type"}' \
    "$src/aidl_language_l.ll" >scanner.ll
flex -o aidl_language_l.cpp scanner.ll
sed 's/kMaxUserSetMethoId/kMaxUserSetMethodId/g' "$src/aidl.cpp" > aidl.cpp
awk '/name: "libaidl-common"/{p=1} p && /^}/ {exit} p && /"[^"]+\.cpp"/ {split($0,a,"\""); print a[2]}' \
    "$src/Android.bp" > sources
flags=(-std=c++17 -O1 -I. -I"$src" -I"$core/base/include" -I"$core/liblog/include" -I"$core/libutils/include")
while read -r name; do
    input="$src/$name"
    [[ $name != aidl.cpp ]] || input=aidl.cpp
    clang++ "${flags[@]}" -c "$input" -o "${name%.cpp}.o"
done < sources
for input in aidl_language_{l,y}.cpp "$src/main_cpp.cpp" "$core"/base/{strings,stringprintf,logging,file,threads}.cpp; do
    clang++ "${flags[@]}" -c "$input" -o "$(basename "$input" .cpp).o"
done
clang++ ./*.o -o aidl-cpp
lipo -verify_arch arm64 aidl-cpp
mv aidl-cpp "$out/"
