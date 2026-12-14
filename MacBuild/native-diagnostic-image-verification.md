# macOS ARM64 diagnostic image verification

Resumed candidate build completed all 1585 remaining Ninja tasks. Darwin image generation uses the explicit BSD date and du paths. Archive audit passed for 170 Darwin and 1564 Android thin archives. The packaging run verified MNG r18 platform CIL and setup-lock context, and checkvintf reported COMPATIBLE. checkvintf warned that the device manifest and kernel release do not specify a kernel FCM version. The four images passed SHA-256 verification and k518-restore --check on the Mac.

This evidence covers the resumed diagnostic candidate and offline checks. The clean standalone build, Android17_MNG r18 vendor feature parity, and boot on TEST are not verified here. No flash was performed.

## Output image sizes and SHA-256

```text
boot.img 33554432
resource.img 16777216
system.img 973078528
vendor1-prefix.img 234881024
d07ad9e3f167dcd4f3fddd4bf68945f8b71cfc039ff601720f980e8cb5b9018b  images/boot.img
31364022c5c00f7930cdb01c10bdb19e6256b621ec46dff9fa5f6685da7d39e0  images/resource.img
eb62ea3f358eff48f35e203a443765d86fec86d95db61c179139f9f4967580f6  images/system.img
451cdf7ef9cad1eb72397cf7c3be2ad19328e6401d3cd908e6a2cccf66254283  images/vendor1-prefix.img
```
