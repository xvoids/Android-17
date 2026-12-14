# Native Q ARMv7 Scudo Minimal link probe

Linked source-built LLVM revision 339339a0401a5c13211e93775ab9364e5c5aad24 objects with the Q ARM GCC runtime, vendor Bionic CRT and LLNDK dependencies. Explicitly retained the 56 GCC runtime exports present in the MNG r18 reference. Restored default visibility on FlagParser::Alloc, unknown_flags and the Scudo shared-TSD PThreadKey. Used linker assignments immediately before .bss for _edata, at .bss start for __bss_start, and at its end for _end.

The resulting ELF matches the MNG r18 reference header fields, SONAME, all 111 exports, object name and size pairs, and the libc, libdl and liblog dependency set. This checks exported metadata. Internal section layout differs and device execution and clean-script integration remain unverified.
