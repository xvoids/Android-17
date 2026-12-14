# MNG r18 vendor imports and VNDK 29 symbol differences

Scanned dynamic symbol tables of 2,204 ELF files under extracted MNG r18
system, vendor and APEX trees. The name-only intersection with missing
candidate exports yielded 3,666 possible provider/consumer rows across those
trees. The intersection deliberately ignored ELF versions and does not
resolve Android linker namespaces.

Within vendor, the intersection for strong undefined symbols contained five
distinct names across five ELF files. These were __aeabi_memclr,
__aeabi_memclr4, __aeabi_memclr8, __aeabi_memset and __aeabi_memset4.
The extracted runtime APEX bionic libc exports all five at LIBC_N.
Direct inspection of the vendor libgui and OMX service imports confirmed
the LIBC_N version where those binaries use the names.

This screen prioritizes the remaining discrepancies. It does not show
resolution for every candidate consumer, runtime loading, private ABI
preservation or final image VINTF compatibility.
