# Android Q VNDK 29 graph replay on macOS ARM64

The saved vndk-piex-opt.ninja graph resolves all 248 Soong targets in the payload inventory. The Bash dispatcher dry-run scheduled 340 actions against its existing outputs. Real replay exposed modern Clang warning and native linker issues; the action count changes as build actions and their flags change.

Use the native ld.lld from the Android 17 Darwin toolchain for ELF links. Remove the obsolete -Wno-return-std-move-in-c++11 flag. Keep TMPDIR, TMP and TEMP inside the build volume and use modern Bash for the legacy toc.sh and strip.sh helpers: macOS system Bash still tried to put here-document scratch files on a full system disk.

Replay passed the previous failure points after applying source-scoped warning overrides to libunwind, libbase, libcutils, libprocessgroup, libutils, libhidl and libhwbinder. The replay reached LLVM host support compilation, where unused-but-set-variable and nontrivial-memcall are now being tested as nonfatal diagnostics. These are replay findings; neither clean graph regeneration nor full VNDK recompilation is verified by them.


## Completed diagnostic replay

The final Ninja replay completed 338/338 remaining actions and exited 0 with all 248 Soong targets requested. The Bash packaging scripts used these output paths plus three previously source-built compiler-rt libraries. Signed APEX SHA-256: 03d2ff5a682be16174fdaa846c12305ca10dacee1a4fdfd6048c32eca611f83a. ZIP alignment, AVB signature and payload hashtree verification passed. This was an incremental replay of a locally generated graph, using the diagnostic AVB identity. It does not certify fresh graph generation, a clean build or TEST upgrade compatibility.

## Fresh output graph

Regenerated the Android Q graph in a new output directory from the prepared source tree and the final files-vndk-rs-v12 Blueprint list. The local generator needs the HIDL and LLVM/Clang plugins and must run from a copy inside the output directory. Added two empty legacy VTS defaults strictly for this diagnostic graph. After staging ARM64 hidl-gen, aidl-cpp and sbox, Ninja dry-run accepted all 248 requested Soong outputs. The generator and host tools were already available from earlier source builds, so this does not verify bootstrap from an empty checkout.

## Fresh output compilation

The freshly generated graph built all 248 Soong targets in the new output directory. The final resume completed 2738/2738 actions, exit 0. This run used a workspace-local python alias to Python 3 for the legacy LLNDK generator and selected Clang integrated assembly for libcrypto_no_clang ARM assembly. Packaging these outputs plus the three earlier source-built compiler-rt libraries produced SHA-256 12432e2aa011c7ca8afb08f4db0f65b09cd76461fe6389e9a0849dbc72c05e37; ZIP alignment, AVB signature and payload hashtree verification passed. Build inputs still include the prepared Q source tree and host tools, and the output uses diagnostic signing.
