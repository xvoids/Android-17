#!/bin/bash
# Build the Q HIDL host generator with Apple Clang and GNU Bison 3.8.
set -euo pipefail
[[ $# == 4 ]] || { echo "usage: $0 HIDL_TOOLS SYSTEM_CORE BISON NEW_OUTPUT" >&2; exit 2; }
src=$(cd "$1" && pwd -P)
core=$(cd "$2" && pwd -P)
bison=$(cd "$(dirname "$3")" && pwd -P)/$(basename "$3")
mkdir "$4"
out=$(cd "$4" && pwd -P)
work=$(mktemp -d "$out/.compile.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
cd "$work"
mkdir -p tmp hidl-tools
sed -e "s@<openssl/sha.h>@<CommonCrypto/CommonDigest.h>@" -e "s/SHA256_DIGEST_LENGTH/CC_SHA256_DIGEST_LENGTH/g" -e "s/^    SHA256(/    CHECK_LE(fileContent.size(), UINT32_MAX);\n    CC_SHA256(/" "$src/hashing/Hash.cpp" > hidl-tools/Hash.cpp
cp "$src/EnumType.cpp" "$src/generateCpp.cpp" hidl-tools/
sed '/^--- a\/libhidl\//,$d' "$(cd "$(dirname "$0")" && pwd -P)/q-hidl-clang22.patch" | patch -s -p1
patch -s -p1 < "$(cd "$(dirname "$0")" && pwd -P)/q-hidl-wifi-nan.patch"
export TMPDIR="$PWD/tmp"
sed -e '/^%pure-parser$/d' -e 's/^%error-verbose$/%define parse.error verbose/' "$src/hidl-gen_y.yy" >grammar.yy
"$bison" --defines=hidl-gen_y.h -o hidl-gen_y.cpp grammar.yy
awk '{print} /^#include "hidl-gen_y.h"$/ {print "#define YYSTYPE yy::parser::semantic_type";print "#define YYLTYPE yy::parser::location_type"}' "$src/hidl-gen_l.ll" >scanner.ll
flex -o hidl-gen_l.cpp scanner.ll
flags=(-std=c++17 -O1 -Wno-deprecated-declarations -I. -I"$src" -I"$core/base/include" -I"$core/liblog/include" -I"$core/libutils/include")
for inc in host_utils/include host_utils/include/hidl-util utils/include utils/include/hidl-util hashing/include hashing/include/hidl-hash; do flags+=(-I"$src/$inc"); done
for file in "$src"/*.cpp "$src"/host_utils/*.cpp "$src"/utils/*.cpp "$src"/hashing/*.cpp hidl-gen_{l,y}.cpp "$core"/base/{strings,stringprintf,logging,file,threads}.cpp; do
    case ${file##*/} in Hash.cpp|EnumType.cpp|generateCpp.cpp) file="$work/hidl-tools/${file##*/}";; esac
    clang++ "${flags[@]}" -c "$file" -o "$(basename "$file" .cpp).o"
done
clang++ -Wl,-dead_strip ./*.o -o hidl-gen
lipo -verify_arch arm64 hidl-gen
mv hidl-gen "$out/"
