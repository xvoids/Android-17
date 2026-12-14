#!/bin/bash
# Compile the original LLVM Scudo Minimal source for API 29 ARMv7.
set -euo pipefail
if [[ $# != 3 ]]; then
    echo "usage: $0 COMPILER_RT_SOURCE BIONIC_SOURCE NEW_OUTPUT" >&2
    exit 2
fi
rt=$(cd "$1" && pwd -P)
bionic=$(cd "$2" && pwd -P)
[[ $(git -C "$rt" rev-parse HEAD) == 339339a0401a5c13211e93775ab9364e5c5aad24 ]]
mkdir "$3"
out=$(cd "$3" && pwd -P)
mkdir "$out/objects"
work=$(mktemp -d "$out/.compile.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
export TMPDIR="$work"
cxx=$(xcrun -f clang++)
flags=(--target=armv7a-linux-androideabi29 -march=armv7-a -mfpu=neon
       -fPIC -O2 -fno-exceptions -fno-rtti -fvisibility=hidden -fno-builtin
       -nostdinc++ -I "$rt/lib")
for path in include kernel/android/uapi kernel/uapi/asm-arm kernel/uapi; do
    flags+=(-isystem "$bionic/libc/$path")
done
sources() {
    awk -v name="$2" '$0=="set("name {on=1; next} on {end=sub(/\).*/, ""); if(NF)print $1; if(end)exit}' "$rt/lib/$1/CMakeLists.txt"
}
compile() {
    local group=$1 file=$2 input output
    shift 2
    input="$rt/lib/$group/$file"
    output="$out/objects/$file.o"
    case "$file" in
      sanitizer_flag_parser.cc)
        sed -e 's/^LowLevelAllocator FlagParser::Alloc;/__attribute__((visibility("default"))) &/' \
            -e 's/^UnknownFlags unknown_flags;/__attribute__((visibility("default"))) &/' \
            "$input" > "$work/$file"
        input="$work/$file"
        ;;
      scudo_tsd_shared.cpp)
        sed 's/^pthread_key_t PThreadKey;/__attribute__((visibility("default"))) &/' "$input" > "$work/$file"
        input="$work/$file"
        ;;
      scudo_new_delete.cpp)
        output="$out/new-delete.o"
        ;;
    esac
    "$cxx" "${flags[@]}" -I "$rt/lib/$group" "$@" -c "$input" -o "$output"
}
compile_list() {
    local group=$1 list=$2 file
    shift 2
    while read -r file; do
        compile "$group" "$file" "$@"
    done < <(sources "$group" "$list")
}
for list in SANITIZER_SOURCES_NOTERMINATION SANITIZER_LIBCDEP_SOURCES; do
    compile_list sanitizer_common "$list" -DHAVE_RPC_XDR_H=0
done
for file in sanitizer_linux_x86_64.S sanitizer_linux_mips64.S; do
    compile sanitizer_common "$file"
done
compile_list interception INTERCEPTION_SOURCES
compile_list scudo SCUDO_SOURCES -fbuiltin
compile scudo scudo_new_delete.cpp -fbuiltin
test "$(find "$out/objects" -name '*.o' | wc -l)" -eq 59
