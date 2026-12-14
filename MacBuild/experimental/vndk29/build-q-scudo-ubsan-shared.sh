#!/bin/bash
# Build the full Scudo and standalone UBSan ARM shared libraries.
set -euo pipefail
[[ $# == 6 ]] || { echo "Usage: $0 COMPILER_RT LLVM_PREFIX Q_SOURCE SOONG_OUT SCUDO_OBJECTS NEW_OUTPUT" >&2; exit 2; }
rt=$(cd "$1" && pwd -P)
tool=$(cd "$2" && pwd -P)
src=$(cd "$3" && pwd -P)
soong=$(cd "$4" && pwd -P)
scudo=$(cd "$5" && pwd -P)
[[ $(git -C "$rt" rev-parse HEAD) == 339339a0401a5c13211e93775ab9364e5c5aad24 ]]
mkdir "$6"
out=$(cd "$6" && pwd -P)
mkdir "$out/tmp" "$out/full" "$out/ubsan"
export TMPDIR="$out/tmp" TMP="$out/tmp" TEMP="$out/tmp"
cc="$tool/bin/clang++"
ld="$tool/bin/ld.lld"
[[ -x $cc && -x $ld ]]
lipo -verify_arch arm64 "$cc"
flags=(-target armv7a-linux-androideabi29 -nostdinc++ -isystem "$src/external/libcxx/include" -isystem "$src/external/libcxxabi/include" -fPIC -O2 -fno-exceptions -fno-rtti -fvisibility=hidden -I"$rt/lib")
for path in include kernel/android/uapi kernel/uapi/asm-arm kernel/uapi; do
    flags+=(-isystem "$src/bionic/libc/$path")
done
for group in SANITIZER_COVERAGE_SOURCES SANITIZER_SYMBOLIZER_SOURCES; do
    awk -v n="$group" '$0=="set("n {p=1;next} p {if($0~/\)/)exit; print $1}' "$rt/lib/sanitizer_common/CMakeLists.txt" |
    while IFS= read -r file; do
        tls=()
        [[ $file != sanitizer_coverage_libcdep_new.cc ]] || tls=(-femulated-tls)
        [[ $file != sanitizer_unwind_linux_libcdep.cc ]] || tls=(-fvisibility=default)
        "$cc" "${flags[@]}" ${tls[@]+"${tls[@]}"} -c "$rt/lib/sanitizer_common/$file" -o "$out/full/$file.o"
    done
done
for file in ubsan_diag.cc ubsan_init.cc ubsan_flags.cc ubsan_handlers.cc ubsan_monitor.cc ubsan_value.cc; do
    "$cc" "${flags[@]}" -c "$rt/lib/ubsan/$file" -o "$out/full/$file.o"
    "$cc" "${flags[@]}" -DUBSAN_CAN_USE_CXXABI -c "$rt/lib/ubsan/$file" -o "$out/ubsan/$file.o"
done
"$cc" "${flags[@]}" -fno-emulated-tls -c "$rt/lib/sanitizer_common/sanitizer_coverage_libcdep_new.cc" -o "$out/ubsan/coverage-native.o"
"$cc" "${flags[@]}" -c "$rt/lib/sanitizer_common/sanitizer_termination.cc" -o "$out/ubsan/termination.o"
for file in ubsan_diag_standalone.cc ubsan_init_standalone.cc ubsan_signals_standalone.cc ubsan_handlers_cxx.cc ubsan_type_hash.cc ubsan_type_hash_itanium.cc ubsan_type_hash_win.cc; do
    "$cc" "${flags[@]}" -frtti -DUBSAN_CAN_USE_CXXABI -c "$rt/lib/ubsan/$file" -o "$out/ubsan/$file.o"
done
cat > "$out/boundaries.ld" <<'LINKER'
SECTIONS {
  _edata = .;
  __bss_start = ADDR(.bss);
  _end = ADDR(.bss) + SIZEOF(.bss);
} INSERT BEFORE .bss;
LINKER
base=()
for file in "$scudo/objects/"*.o; do case "$file" in */scudo_*) ;; *) base+=("$file");; esac; done
common=()
for file in "$out/full/"*.o; do case "$file" in */ubsan_*) ;; *) common+=("$file");; esac; done
o="$soong/.intermediates"
crt="$o/bionic/libc/crtbegin_so/android_arm_armv7-a-neon_vendor/crtbegin_so.o"
gcc=${K518_Q_GCC_ARCHIVE:-$src/prebuilts/gcc/linux-x86/arm/arm-linux-androideabi-4.9/lib/gcc/arm-linux-androideabi/4.9.x/libgcc.a}
[[ -f $gcc ]]
unwind=${K518_Q_UNWIND_ARCHIVE:-$o/build/soong/libgcc_stripped/android_arm_armv7-a-neon_vendor_static/libgcc_stripped.a}
[[ -f $unwind ]]
libs=("$o/bionic/libc/libc.llndk/android_arm_armv7-a-neon_vendor_shared/libc.so" "$o/bionic/libdl/libdl.llndk/android_arm_armv7-a-neon_vendor_shared/libdl.so" "$o/system/core/liblog/liblog.llndk/android_arm_armv7-a-neon_vendor_shared/liblog.so" "$o/external/libcxx/libc++/android_arm_armv7-a-neon_vendor_shared/libc++.so")
probe_flags=()
if [[ -n ${K518_SCUDO_KEEP_SYMBOLS:-} ]]; then
    while IFS= read -r symbol; do
        [[ $symbol =~ ^[A-Za-z_][A-Za-z0-9_]*$ ]] || exit 1
        probe_flags+=(-u "$symbol")
    done < "$K518_SCUDO_KEEP_SYMBOLS"
fi
if [[ -n ${K518_SCUDO_LOCAL_MAP:-} ]]; then
    [[ -s $K518_SCUDO_LOCAL_MAP ]]
    probe_flags+=("--version-script=$K518_SCUDO_LOCAL_MAP")
fi
link() {
    local name=$1
    shift
    "$ld" -m armelf -shared --no-undefined -z global ${probe_flags[@]+"${probe_flags[@]}"} -T "$out/boundaries.ld" -soname "$name" -o "$out/$name" "$crt" "$@" -u __emutls_register_common "$gcc" "$unwind" --no-as-needed "${libs[@]}"
}
link libclang_rt.scudo-arm-android.so "$scudo/objects/"*.o "$scudo/new-delete.o" "$out/full/"*.o
ubsan_common=()
for file in "${common[@]}"; do case "$file" in */sanitizer_coverage_libcdep_new.cc.o) ;; *) ubsan_common+=("$file");; esac; done
link libclang_rt.ubsan_standalone-arm-android.so "${base[@]}" "${ubsan_common[@]}" "$out/ubsan/"*.o
shasum -a 256 "$out/"*.so
