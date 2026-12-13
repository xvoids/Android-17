#!/bin/bash
# Replay the verified warning and tool adjustments onto an Android Q Ninja graph.
set -euo pipefail
[[ $# == 8 || $# == 10 ]] || { echo "Usage: $0 GRAPH OVERRIDES LLD TOC STRIP MINIJAIL_CONSTANTS MINIJAIL_SYSCALLS OUTPUT [LLNDK CLANG_VERSION]" >&2; exit 2; }
input=$(realpath "$1")
overrides=$(realpath "$2")
for tool in "$3" "$4" "$5" "$6" "$7"; do
    [[ $tool == /* && $tool != *[[:space:]]* && -x $tool ]]
done
llndk=${9:-}
version=${10:-}
q_versioner=${K518_Q_VERSIONER:-}
q_libgcc=${K518_Q_LIBGCC_ARCHIVE:-}
q_atomic=${K518_Q_LIBATOMIC_ARCHIVE:-}
for archive in "$q_libgcc" "$q_atomic"; do
    [[ -z $archive || ( $archive =~ ^/[A-Za-z0-9_./+-]+$ && -f $archive ) ]]
done
if [[ -n $q_versioner ]]; then
    [[ $q_versioner == /* && $q_versioner != *[[:space:]]* && -x $q_versioner ]]
fi
if [[ $# == 10 ]]; then
    for tool in "$llndk" "$version"; do
        [[ $tool == /* && $tool != *[[:space:]]* && -x $tool ]]
    done
fi
[[ ! -e $8 && ! -L $8 ]]
tmp=$(mktemp "$(dirname "$8")/.graph.XXXXXXXX")
trap 'unlink "$tmp" 2>/dev/null || true' EXIT
awk -F '\t' -v lld="$3" -v toc="$4" -v strip="$5" -v constants="$6" -v syscalls="$7" -v llndk="$llndk" -v version="$version" -v q_versioner="$q_versioner" -v q_libgcc="$q_libgcc" -v q_atomic="$q_atomic" '
    NR == FNR {
        if (NF != 3 || ($1 != "source" && $1 != "variable") ||
            $3 !~ /^-Wno-error=[A-Za-z0-9_+-]+( -Wno-error=[A-Za-z0-9_+-]+)*$/ ||
            (($1 SUBSEP $2) in flags)) exit 1
        flags[$1,$2]=$3
        next
    }
    /^build / { unit="" }
    /: g\.cc\.cc / { unit=$0; sub(/^.*: g\.cc\.cc /,"",unit); sub(/ .*/,"",unit) }
    /^    cFlags = / {
        if (("source" SUBSEP unit) in flags) $0=$0 " " flags["source",unit]
    }
    /^m\.libcrypto_no_clang_.*\.asflags = / { sub(/-no-integrated-as/, "-fintegrated-as") }
    /^g\.config\.DarwinArm64ClangLdflags = / { $0=$0 " --ld-path=/usr/bin/ld" }
    /^m\./ {
        key=$0
        sub(/ = .*/,"",key)
        if (("variable" SUBSEP key) in flags) $0=$0 " " flags["variable",key]
    }
    {
        if (q_versioner != "" && /^g\.cc\.versionerCmd = /) $0="g.cc.versionerCmd = " q_versioner
        if (q_libgcc != "") gsub(/prebuilts\/gcc\/linux-x86\/arm\/arm-linux-androideabi-4\.9\/lib\/gcc\/arm-linux-androideabi\/4\.9\.x\/libgcc\.a/, q_libgcc)
        if (q_atomic != "") gsub(/prebuilts\/gcc\/linux-x86\/arm\/arm-linux-androideabi-4\.9\/arm-linux-androideabi\/lib\/libatomic\.a/, q_atomic)
        gsub(/ -format=gnu/," --format=gnu")
        gsub(/-Wno-return-std-move-in-c\+\+11/,"")
        gsub(/-fuse-ld=lld/,"--ld-path=" lld)
        if (index($0, "    command = ${ldCmd} -nostdlib -no-pie -Wl,-r ") == 1) sub(/-nostdlib/, "--ld-path=" lld " -nostdlib")
        gsub(/build\/soong\/scripts\/toc\.sh/,toc)
        gsub(/build\/soong\/scripts\/strip\.sh/,strip)
        gsub(/external\/minijail\/gen_constants\.sh/,constants)
        gsub(/external\/minijail\/gen_syscalls\.sh/,syscalls)
        if (llndk != "") {
            gsub(/build\/soong\/cc\/gen_stub_libs\.py/,llndk)
            gsub(/external\/clang\/clang-version-inc\.py \$\{in\}/,version " external/clang/version.py ${in}")
        }
        print
    }
' "$overrides" "$input" > "$tmp"
mv -n "$tmp" "$8"
[[ ! -e $tmp ]]
