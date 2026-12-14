#!/bin/bash
# Link source-built Android Q Scudo objects for the K518 VNDK29 APEX.
set -euo pipefail
if [[ $# != 9 ]]; then
    echo "usage: $0 LD_LLD OBJECTS NEW_DELETE CRTBEGIN LIBGCC LIBC LIBDL LIBLOG NEW_OUTPUT" >&2
    exit 2
fi
ld=$1
objects=$2
new_delete=$3
crtbegin=$4
libgcc=$5
libc=$6
libdl=$7
liblog=$8
mkdir "$9"
output=$(cd "$9" && pwd -P)
name=libclang_rt.scudo_minimal-arm-android.so
cat > "$output/boundaries.ld" <<'LINKER'
SECTIONS {
  _edata = .;
  __bss_start = ADDR(.bss);
  _end = ADDR(.bss) + SIZEOF(.bss);
} INSERT BEFORE .bss;
LINKER
keep=()
while read -r symbol; do
    keep+=(-u "$symbol")
done <<'SYMBOLS'
_Unwind_Backtrace
_Unwind_Complete
_Unwind_DeleteException
_Unwind_ForcedUnwind
_Unwind_GetCFA
_Unwind_GetDataRelBase
_Unwind_GetLanguageSpecificData
_Unwind_GetRegionStart
_Unwind_GetTextRelBase
_Unwind_RaiseException
_Unwind_Resume
_Unwind_Resume_or_Rethrow
_Unwind_VRS_Get
_Unwind_VRS_Pop
_Unwind_VRS_Set
___Unwind_Backtrace
___Unwind_ForcedUnwind
___Unwind_RaiseException
___Unwind_Resume
___Unwind_Resume_or_Rethrow
__aeabi_idiv0
__aeabi_ldiv0
__aeabi_llsl
__aeabi_llsr
__aeabi_uidiv
__aeabi_uidivmod
__aeabi_uldivmod
__aeabi_unwind_cpp_pr0
__aeabi_unwind_cpp_pr1
__aeabi_unwind_cpp_pr2
__ashldi3
__divdi3
__gnu_Unwind_Backtrace
__gnu_Unwind_ForcedUnwind
__gnu_Unwind_RaiseException
__gnu_Unwind_Restore_VFP
__gnu_Unwind_Restore_VFP_D
__gnu_Unwind_Restore_VFP_D_16_to_31
__gnu_Unwind_Restore_WMMXC
__gnu_Unwind_Restore_WMMXD
__gnu_Unwind_Resume
__gnu_Unwind_Resume_or_Rethrow
__gnu_Unwind_Save_VFP
__gnu_Unwind_Save_VFP_D
__gnu_Unwind_Save_VFP_D_16_to_31
__gnu_Unwind_Save_WMMXC
__gnu_Unwind_Save_WMMXD
__gnu_ldivmod_helper
__gnu_uldivmod_helper
__gnu_unwind_execute
__gnu_unwind_frame
__lshrdi3
__restore_core_regs
__udivdi3
__udivsi3
restore_core_regs
SYMBOLS
inputs=("$objects"/*.o)
[[ -f ${inputs[0]} ]]
local_map=()
if [[ -n ${K518_SCUDO_LOCAL_MAP:-} ]]; then
    [[ -s $K518_SCUDO_LOCAL_MAP ]]
    local_map=("--version-script=$K518_SCUDO_LOCAL_MAP")
fi
"$ld" -m armelf -shared --no-undefined -z global "${local_map[@]}" -T "$output/boundaries.ld" \
    -soname "$name" -o "$output/$name" "$crtbegin" "${inputs[@]}" "$new_delete" \
    "${keep[@]}" "$libgcc" --no-as-needed "$libc" "$libdl" "$liblog"
