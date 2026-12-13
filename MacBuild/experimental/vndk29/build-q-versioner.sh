#!/bin/bash
# Build the Q header versioner from Bionic and libbase with native Homebrew LLVM.
set -euo pipefail
[[ $# == 4 ]] || { echo "usage: $0 BIONIC SYSTEM_CORE LLVM_PREFIX NEW_OUTPUT" >&2; exit 2; }
script_dir=$(cd "$(dirname "$0")" && pwd -P)
bionic=$(cd "$1" && pwd -P)
core=$(cd "$2" && pwd -P)
llvm=$(cd "$3" && pwd -P)
mkdir "$4"
out=$(cd "$4" && pwd -P)
work=$(mktemp -d "$out/.compile.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
cd "$work"
mkdir tmp
export TMPDIR="$PWD/tmp"
git -C "$bionic" archive HEAD tools/versioner/src | tar -xf -
git apply "$script_dir/q-versioner-llvm22.patch"
if grep -q 'setVirtualFileSystem(' "$llvm/include/clang/Frontend/CompilerInstance.h"; then
    sed -i '' 's/Compiler\.createFileManager(vfs);/Compiler.setVirtualFileSystem(vfs);/' tools/versioner/src/Driver.cpp
fi
sdk=$(xcrun --show-sdk-path)
runtime_path="$llvm/lib"
if otool -L "$llvm/lib/libclang-cpp.dylib" | grep -q '@rpath/libc++.dylib'; then
    # The Android toolchain ships a private libc++; loading it next to macOS
    # libc++ corrupts locale ownership. Keep one C++ runtime in this process.
    mkdir "$out/lib"
    printf 'void k518_cxx_shim_marker(void) {}\n' | /usr/bin/clang -dynamiclib -x c - -o "$out/lib/libc++.dylib" \
        -Wl,-install_name,@rpath/libc++.dylib \
        -Wl,-reexport_library,"$sdk/usr/lib/libc++.1.tbd" \
        -Wl,-reexport_library,"$sdk/usr/lib/system/libunwind.tbd"
    for lib in libclang-cpp.dylib libLLVM.dylib libedit.0.dylib libxml2.16.dylib libncurses.6.dylib; do
        [[ -f $llvm/lib/$lib ]]
        ln -s "$llvm/lib/$lib" "$out/lib/$lib"
    done
    runtime_path="$out/lib"
fi
flags=(-std=c++17 -fno-rtti -O1 -isysroot "$sdk" -I"$llvm/include" -I"$core/base/include")
for file in tools/versioner/src/*.cpp "$core/base/file.cpp" "$core/base/strings.cpp"; do
    obj=$(basename "$file" .cpp).o
    "$llvm/bin/clang++" "${flags[@]}" -c "$file" -o "$obj"
done
"$llvm/bin/clang++" --ld-path=/usr/bin/ld -isysroot "$sdk" -Wl,-dead_strip -Wl,-rpath,"$runtime_path" ./*.o -L"$llvm/lib" -lclang-cpp -lLLVM -o versioner
status=0
./versioner -h > "$work/help.log" 2>&1 || status=$?
if [[ $status != 0 && $status != 1 ]]; then cat "$work/help.log" >&2; exit "$status"; fi
lipo -verify_arch arm64 versioner
mv versioner "$out/versioner"
