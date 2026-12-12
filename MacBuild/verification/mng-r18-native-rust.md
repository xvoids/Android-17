# Native Rust in the resumed MNG r18 build

On macOS ARM64, the workspace-guarded no-Python build compiled LLVM 21.1.8 and Rust 1.93.1-dev (01f6ddf7588f42ae2d7eb0a2f21d44e8e96674cf) from source and built Clippy. The Android ARMv7 libraries linked a test module. ELF inspection identified ELF32 and ARM and found the exported k518_threads symbol. The private sysroot came from Android NDK r30 and the verified archive SHA-256 was 753611f410d002cfcd3f3dc2ef49aad532089d3180b436c060a90bf0fcb64df2.

The Android build tree received this Rust toolchain. The separate host rustfmt 1.8.0 input passed its package checksum. The host Rust ASan test passed live allocation and redzone checks using the runtime prepared from the verified LLVM 23.1.7 package. This is resumed-stage evidence and does not establish a clean end-to-end firmware build.
