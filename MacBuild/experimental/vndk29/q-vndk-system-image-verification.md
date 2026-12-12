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
