# Native K518 system image with source-built VNDK 29

The resumed Darwin ARM64 image build installed the VNDK 29 APEX containing 251 source-built libraries. The staging APEX SHA-256 matches the documented probe (cbbf2ec76c7ee71f123347988b4a7940de68c8300a4ab4571c6132adda922347). The final image passed checkvintf (COMPATIBLE), SHA-256 and k518-restore --check.

The probe uses a different AVB public key from r18. This evidence does not establish on-device APEX activation, upgrade compatibility with existing /data or automation of the clean build. No flash was performed.

```text
d07ad9e3f167dcd4f3fddd4bf68945f8b71cfc039ff601720f980e8cb5b9018b  images/boot.img
31364022c5c00f7930cdb01c10bdb19e6256b621ec46dff9fa5f6685da7d39e0  images/resource.img
1a28e8d84dc3970f3265a562a85d4f3da2259ceb53ea4af57c9dc1fb799f9e1f  images/system.img
63f8751cfd48df409aea136a729f50e57e3b0f5fd854dc6ce1f1ab1957237d91  images/vendor1-prefix.img
```
