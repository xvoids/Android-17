#!/bin/bash
set -euo pipefail
rt=$(cd "$1" && pwd -P)
bionic=$(cd "$2" && pwd -P)
out=$(cd "$3" && pwd -P)
# Source lists and Android ARM auxiliary assembly below are for this LLVM revision.
test "$(git -C "$rt" rev-parse HEAD)" = 339339a0401a5c13211e93775ab9364e5c5aad24
mkdir "$out/objects" "$out/tmp"
export TMPDIR="$out/tmp"
cxx=$(xcrun -f clang++)
flags=(--target=armv7a-linux-androideabi29 -march=armv7-a -mfpu=neon -fPIC -O2 -fno-exceptions -fno-rtti -fvisibility=hidden -fno-builtin -nostdinc++ -I "$rt/lib")
for h in include kernel/android/uapi kernel/uapi/asm-arm kernel/uapi; do flags+=(-isystem "$bionic/libc/$h"); done
compile() {
    local group=$1 file=$2
    shift 2
    "$cxx" "${flags[@]}" "$@" -c "$rt/lib/$group/$file" -o "$out/objects/$file.o"
}
sources() {
    awk -v name="$2" '$0=="set("name {on=1; next} on {end=sub(/\).*/, ""); if(NF)print $1; if(end)exit}' "$rt/lib/$1/CMakeLists.txt"
}
for list in SANITIZER_SOURCES_NOTERMINATION SANITIZER_LIBCDEP_SOURCES; do
    for f in $(sources sanitizer_common "$list"); do compile sanitizer_common "$f" -DHAVE_RPC_XDR_H=0; done
done
for f in sanitizer_linux_x86_64.S sanitizer_linux_mips64.S; do compile sanitizer_common "$f"; done
for f in $(sources interception INTERCEPTION_SOURCES); do compile interception "$f"; done
for f in $(sources scudo SCUDO_SOURCES); do compile scudo "$f" -fbuiltin; done
archive="$out/libclang_rt.scudo_minimal-arm-android.a"
arm-none-eabi-ar crs "$archive" "$out"/objects/*.o
arm-none-eabi-ld -r --whole-archive "$archive" --no-whole-archive -o "$out/scudo-linked.o"
arm-none-eabi-objdump -f "$archive" | awk '/file format/ {n++; if($NF!="elf32-littlearm")bad++} END {print n, "ARM members"; exit (n != 59 || bad)}'
