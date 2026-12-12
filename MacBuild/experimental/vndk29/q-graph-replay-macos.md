# Android Q VNDK 29 graph replay on macOS ARM64

The saved vndk-piex-opt.ninja graph resolves all 248 Soong targets in the payload inventory. The Bash dispatcher dry-run scheduled 340 actions against its existing outputs. Real replay exposed modern Clang warning and native linker issues; the action count changes as build actions and their flags change.

Use the native ld.lld from the Android 17 Darwin toolchain for ELF links. Remove the obsolete -Wno-return-std-move-in-c++11 flag. Keep TMPDIR, TMP and TEMP inside the build volume and use modern Bash for the legacy toc.sh and strip.sh helpers: macOS system Bash still tried to put here-document scratch files on a full system disk.

Replay passed the previous failure points after applying source-scoped warning overrides to libunwind, libbase, libcutils, libprocessgroup, libutils, libhidl and libhwbinder. The replay reached LLVM host support compilation, where unused-but-set-variable and nontrivial-memcall are now being tested as nonfatal diagnostics. These are replay findings; neither clean graph regeneration nor full VNDK recompilation is verified by them.

