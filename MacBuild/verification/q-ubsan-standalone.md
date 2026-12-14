# Native Q ARMv7 UBSan Standalone probe

Built the UBSan, standalone and C++ ABI source groups from compiler-rt 339339a0401a5c13211e93775ab9364e5c5aad24 with the sanitizer-common coverage and symbolizer groups. Applied default visibility to the three Android unwinder callback variables. Compiled sanitizer_coverage_libcdep_new.cc with -femulated-tls and used both emulated TLS functions from the same Android Q ARM GCC runtime object.

The native ARMv7 ELF passed header and SONAME comparison, all 154 reference exports, object name and size pairs, and the complete DT_NEEDED comparison against MNG r18. This remains a component-level static verification.
