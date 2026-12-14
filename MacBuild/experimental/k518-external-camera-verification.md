# K518 USB camera image verification

The resumed macOS ARM64 build and packaging completed. The packaged vendor1 prefix contains the HIDL 2.4 USB camera service and its manifest declares @2.4::ICameraProvider/external/0. checkvintf returned COMPATIBLE. SHA-256 and k518-restore --check passed for all four images. This is diagnostic evidence; the device was not flashed and the internal ISP camera remains outside this result.

```text
d07ad9e3f167dcd4f3fddd4bf68945f8b71cfc039ff601720f980e8cb5b9018b  images/boot.img
31364022c5c00f7930cdb01c10bdb19e6256b621ec46dff9fa5f6685da7d39e0  images/resource.img
d66ff5ac68e8fb1846407ee82f19b6d30b609a4fea427cb15c83ec47e20873a1  images/system.img
63f8751cfd48df409aea136a729f50e57e3b0f5fd854dc6ce1f1ab1957237d91  images/vendor1-prefix.img
```
