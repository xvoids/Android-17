# Native K518 system image with source-built VNDK 29

The resumed Darwin ARM64 image build installed the VNDK 29 APEX containing 251 source-built libraries. The staging APEX SHA-256 matches the documented probe (cbbf2ec76c7ee71f123347988b4a7940de68c8300a4ab4571c6132adda922347). The final image passed checkvintf (COMPATIBLE), SHA-256 and k518-restore --check.

The probe uses a different AVB public key from r18. This evidence does not establish on-device APEX activation, upgrade compatibility with existing /data or automation of the clean build. No flash was performed.

```text
d07ad9e3f167dcd4f3fddd4bf68945f8b71cfc039ff601720f980e8cb5b9018b  images/boot.img
31364022c5c00f7930cdb01c10bdb19e6256b621ec46dff9fa5f6685da7d39e0  images/resource.img
1a28e8d84dc3970f3265a562a85d4f3da2259ceb53ea4af57c9dc1fb799f9e1f  images/system.img
63f8751cfd48df409aea136a729f50e57e3b0f5fd854dc6ce1f1ab1957237d91  images/vendor1-prefix.img
```

## Follow-up with the clean target-output APEX

Repacked the four-image diagnostic kit on macOS ARM64 with the APEX from the 3846-action build. A temporary copy of pack-test-kit passed the APEX through the published system insertion patch. The C11 host checker activated 44 APEX packages and checkvintf returned COMPATIBLE. The kit SHA-256 verification and k518-restore --check passed.

Sizes in bytes: boot 33554432, resource 16777216, system 973078528, vendor1 prefix 234881024.

The APEX AVB public key SHA-256 is fc11fd4f5a6efd0876dbf45c141070765aaa8f05ce7add94a1f1abef892eed37. The r18 reference key hash is 9dc2fd70ead4839bf77ab02ee00ee577c901ec836ea11259d44a2ab59c0dc8d8. This mismatch leaves in-place APEX activation and upgrade compatibility unverified. The system and vendor base images came from the existing Mac build tree. No flash was performed.

```text
d07ad9e3f167dcd4f3fddd4bf68945f8b71cfc039ff601720f980e8cb5b9018b  images/boot.img
31364022c5c00f7930cdb01c10bdb19e6256b621ec46dff9fa5f6685da7d39e0  images/resource.img
287111981a70365e66d53217e75e105dc9db6a6769534cfde90281c3c782ef54  images/system.img
63f8751cfd48df409aea136a729f50e57e3b0f5fd854dc6ce1f1ab1957237d91  images/vendor1-prefix.img
```

## Android17_MNG r18 signing identity reproduced

The published AOSP VNDK development inputs from packages/modules/vndk commit 2e2799dd657d16d4456be0674c21784be9114141 reproduce both identities in the r18 reference. The AVB public key and the DER container signing certificate compare byte-for-byte; their SHA-256 digests are 9dc2fd70ead4839bf77ab02ee00ee577c901ec836ea11259d44a2ab59c0dc8d8 and 7904db8af853e2c7d1d3235c12fc683f6902bf9b3c8c37438299e25a8da61ab6, respectively. Fetch inputs with bash fetch-r18-vndk29-signing.sh WORK_PARENT. The helper verifies four SHA-256 digests and keeps the inputs inside its workspace.

Repackaged the 3846-action build outputs with these AOSP inputs. APEX SHA-256: 3633f0376d0644c254c6feae68debd70ae101807ca742d27feda90a5680839f2. Both identities were read back from the output, and ZIP alignment, AVB signature and filesystem hashtree verification passed. After insertion in system, offline VINTF returned COMPATIBLE, all four image digests passed and k518-restore --check passed.

The base images came from the existing Mac build tree. On-device activation and a full build from a clean clone remain unverified.

```text
d07ad9e3f167dcd4f3fddd4bf68945f8b71cfc039ff601720f980e8cb5b9018b  images/boot.img
31364022c5c00f7930cdb01c10bdb19e6256b621ec46dff9fa5f6685da7d39e0  images/resource.img
c62fd1eeab13af0ee59e27c0c22503cce5e1f31bc67431d6f735812a2d83a144  images/system.img
63f8751cfd48df409aea136a729f50e57e3b0f5fd854dc6ce1f1ab1957237d91  images/vendor1-prefix.img
```

## Native Soong systemimage with the matching r18 APEX

Installed the independently source-built VNDK APEX into the board input before invoking macbuild test-images on the existing Android 17 build tree. Ninja installed the package, regenerated linker configuration, and completed all eight scheduled actions including systemimage. Read back the APEX from the generated ext4 system image with debugfs and compared it byte-for-byte to the signed build output. The strict input audit accepted the matching separate build output and rejected a different APEX. This validates incremental Soong integration; clean end-to-end orchestration remains open.

## Fetched Q source VNDK in the K518 image

The VNDK APEX built from the fetched Q target repositories was inserted into an existing source-built system base using pack-test-kit. The extracted EROFS APEX matched the build output byte-for-byte, checkvintf returned COMPATIBLE, the image checksums and k518-restore --check passed. Loader ranges were checked against both protected data ranges. The base system, vendor and boot were existing build outputs. Host tools and ARM runtimes were reused. Device boot and clean end-to-end automation remain unverified.

```text
d07ad9e3f167dcd4f3fddd4bf68945f8b71cfc039ff601720f980e8cb5b9018b  images/boot.img
31364022c5c00f7930cdb01c10bdb19e6256b621ec46dff9fa5f6685da7d39e0  images/resource.img
fcd43f60f09e4404272ad88ef4d1a730c11352b004a7404be477c32e2dcded0d  images/system.img
63f8751cfd48df409aea136a729f50e57e3b0f5fd854dc6ce1f1ab1957237d91  images/vendor1-prefix.img
```

## Source-built Scudo and UBSan in the diagnostic kit

Packed all three freshly compiled Scudo, Scudo minimal and standalone UBSan shared libraries with the 248 source-built Q target libraries. Signed APEX SHA-256: 6e5b4b548541e6d9dd7ef9ff1c5e662040a17fb6b4cda764ad39136d19cc7440. The kit verifier compared the APEX from EROFS to the build output, checkvintf returned COMPATIBLE, the four image hashes passed, and k518-restore --check passed protected-range validation. Base boot, system and vendor and host tools were existing build outputs. Full Scudo and UBSan were linked using NDK and GCC inputs and remain unverified for ABI and device operation. This is diagnostic evidence, not a clean end-to-end release.

```text
d07ad9e3f167dcd4f3fddd4bf68945f8b71cfc039ff601720f980e8cb5b9018b  images/boot.img
31364022c5c00f7930cdb01c10bdb19e6256b621ec46dff9fa5f6685da7d39e0  images/resource.img
9dd3e5b17399aade9d947696aba8922788c89c56b968d9540925c349f4f0d7ab  images/system.img
63f8751cfd48df409aea136a729f50e57e3b0f5fd854dc6ce1f1ab1957237d91  images/vendor1-prefix.img
```

## Script-built shared runtimes in the diagnostic kit

The macOS build-q-scudo-ubsan-shared.sh outputs for full Scudo and standalone UBSan, together with the source-built Scudo minimal library and Q target libraries, were packed and signed into VNDK 29. The resulting APEX was inserted into the existing K518 image bases. APEX readback matched, VINTF returned COMPATIBLE, the four hashes and k518-restore --check passed. This remains an offline diagnostic with existing boot/system/vendor bases, prepared NDK, ARM runtimes and host tools. ABI, device operation and clean full-build automation remain unverified.

```text
d07ad9e3f167dcd4f3fddd4bf68945f8b71cfc039ff601720f980e8cb5b9018b  images/boot.img
31364022c5c00f7930cdb01c10bdb19e6256b621ec46dff9fa5f6685da7d39e0  images/resource.img
dcd9dc37e4deb7bedee5e468fa143a1bf9f11e8b6423296ec806f721a690fc16  images/system.img
63f8751cfd48df409aea136a729f50e57e3b0f5fd854dc6ce1f1ab1957237d91  images/vendor1-prefix.img
```
