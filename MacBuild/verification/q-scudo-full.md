# Native Q ARMv7 full Scudo link probe

Linked source-built LLVM revision 339339a0401a5c13211e93775ab9364e5c5aad24 Scudo and sanitizer-common objects, with UBSAN_SOURCES, sanitizer coverage and symbolizer objects selected from compiler-rt CMakeLists.txt. Excluded UBSan Standalone initialization and C++ ABI handler objects, and used Scudo termination. Kept the shared emulated TLS and Android unwinder visibility fixes used by the standalone UBSan probe. Linked with the Android Q ARM GCC runtime, vendor Bionic CRT and LLNDK dependencies, and C++ runtime.

The result passes the MNG r18 K518 reference ELF header and SONAME comparison, all 191 reference exports, object name and size pairs, and the complete DT_NEEDED comparison. This component-level result does not verify the entire firmware build or device execution.
