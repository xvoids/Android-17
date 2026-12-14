# K518 MNG r18 — native VNDK 29 repack

On macOS ARM64, revision 86c3d2f13e3ac03b183c3d6de428308a1001328b passed pack-test-kit with the resumed LLVM VNDK build described in [the replay notes](../experimental/vndk29/q-graph-replay-macos.md). Used existing platform, boot and host outputs. VNDK was overlaid during packaging. The new pre-Soong path and strict SELinux validation remain unverified. No device write.

Offline checks passed for the MNG installer, Loader ranges, and all 16 SHA256SUMS entries. The protected ranges use exclusive upper bounds.

~~~
system.img 973078528 / 973078528 bytes, Loader LBA [737280, 2637824), Linux LBA [745472, 2646016)
vendor1-prefix.img 234881024 / 234881024 bytes, Loader LBA [5554176, 6012928), Linux LBA [5562368, 6021120)
Protected Linux LBA ranges /data [2646016, 4939776), factory userdata [6041600, 30535680)
Verified MNG installer c16db4e2af34b27afdffe38fe3bea816c13ba2d2 4c996446cca37bd4174c1654f226015b00d838f471f86bd79c3bdf8f511b89d5
APEX activated: 44
COMPATIBLE
448b0fb6d4c0fe92b8f2ccd49122919c6591bb2f30f5c8840e8b7a0176acbc0a  com.android.vndk.v29.apex
d07ad9e3f167dcd4f3fddd4bf68945f8b71cfc039ff601720f980e8cb5b9018b  images/boot.img
31364022c5c00f7930cdb01c10bdb19e6256b621ec46dff9fa5f6685da7d39e0  images/resource.img
a79f0a6388725a60c9f1dd8358858a48946b28db76a84bf181217d9a6cbe0ab3  images/system.img
63f8751cfd48df409aea136a729f50e57e3b0f5fd854dc6ce1f1ab1957237d91  images/vendor1-prefix.img
~~~
