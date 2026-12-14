# MNG r18 diagnostic native boot build

The resumed macOS ARM64 build compiled the kernel, early init and board modules, and packaged the boot image using the K518 board resource and the prepared AOSP tree.

The initial boot attempt stopped when the early display SDK hash inherited a stale current checkout. Commit `190df2a7aebbe69489a397fddd4da335bf6bdd5e` anchors Git object hashing to the build repository. The ramdisk and boot steps succeeded on retry, reusing the compiled kernel.

Boot and Wi-Fi SHA-256 values were checked against the generated manifest:

```text
d07ad9e3f167dcd4f3fddd4bf68945f8b71cfc039ff601720f980e8cb5b9018b  boot.img
3db40898a306c9c1bf8133b9eb798fef175f7415a69d66fb258a5db362f0ec57  radio/rtw_8723d.ko
2e5d74d318f5debbe4df142eaadefaca6c381a0e30241613a8ea470abd9c881a  radio/rtw_8723ds.ko
e5862508da29c5bd7f9639817e6126c7cc080689398cd143c13158cc0ac63365  radio/rtw_8723x.ko
a31a80f644218f0d3587048a4e1903a7d192c2d8f6d6de34456389d717c0c8b7  radio/rtw_core.ko
3d9e28aac87636c8b2912e1eae49780b60c64f7ab26c9c7faf34c672eca844ff  radio/rtw_sdio.ko
9c64e079815a333a3f7b731be7cc0be65206ebc883891659dc8ff5ed36a5e2f5  radio/rtw88/rtw8723d_fw.bin
```

Native EROFS creation and extraction passed. The native Ninja replacement and K518 host and thin-archive patches passed graph preparation. This run has not validated boot on hardware or all four firmware images.

## Native resource partition

The guarded Darwin ARM64 build compiled the packer and compiled the board DTS on the same case-sensitive APFS workspace. The 16,777,216-byte RSCE v0 resource image matched the expected SHA-256 31364022c5c00f7930cdb01c10bdb19e6256b621ec46dff9fa5f6685da7d39e0.

## Thin archives in the resumed platform build

The native Ninja run verified the LLVM thin archive signature in Darwin ARM64 libstats_proto_host.a and Android ARMv7 libasync_safe.a. These are sample outputs from both host and target graph variants. The full archive inventory and system/vendor packaging run after platform compilation.
