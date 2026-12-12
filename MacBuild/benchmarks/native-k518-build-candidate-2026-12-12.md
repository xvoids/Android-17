# Native Mac K518 build result — 2026-12-12

## Status

A complete **diagnostic candidate** build finished on native Apple Silicon macOS. This is not an accepted/release image set: the source kit `k518-source-kit-c02-lzma` is not yet confirmed by an independent clean build, so the generated kit is marked `TEST-ONLY`. Nothing was flashed to TEST.

## Reproducible inputs

- Port revision: `5fcf55af3c441d7441debb336af856fee404b607` (`fix/k518-thin-archive-tests`).
- Source kit: `k518-source-kit-c02-lzma`, 40 archive parts; total 21,085,945,415 bytes; per-part hashes were verified by the build.
- Host target: Darwin ARM64; Android target `aosp_arm-userdebug`.
- Kernel: K518 Linux 5.10.275; full platform graph completed at 138,776/138,776 tasks.

## Timing

Total measured stage time: 22,421 s (6 h 13 min 41 s).

| Stage | Seconds |
| --- | ---: |
| Workspace and tools | 7 |
| Source acquisition and preparation | 4,166 |
| Kernel, Wi-Fi modules, boot | 586 |
| Darwin filesystem/build tools | 144 |
| Native Rust and ARMv7 toolchain | 2,333 |
| Android system/vendor graph | 14,809 |
| Image packaging and validation | 376 |

The graph contained and passed the thin-archive scan: 170 Darwin archives and 1,550 Android archives.

## Validation

- APEX activation: 44.
- `checkvintf --check-compat`: `COMPATIBLE`.
- Installer check `./tools/k518-restore --check`: passed for all package files.
- Package sizes: boot 33,554,432 bytes; resource 16,777,216 bytes; system 973,078,528 bytes; vendor1-prefix 234,881,024 bytes.
- The package SHA-256 manifest is `9eac8241c40d2e7a94fc2e2a8b29d88a9c174fe90e5171d2694bca571c9df823`.

Image SHA-256:

| Image | SHA-256 |
| --- | --- |
| `boot.img` | `d07ad9e3f167dcd4f3fddd4bf68945f8b71cfc039ff601720f980e8cb5b9018b` |
| `resource.img` | `31364022c5c00f7930cdb01c10bdb19e6256b621ec46dff9fa5f6685da7d39e0` |
| `system.img` | `88398b8859eed5600906a01f389436fa2cd7535ce3cbd472b9342e3636efb88d` |
| `vendor1-prefix.img` | `f0d66214908f161f7e07dded30836ca0843938d4c282bbb989b2e1c28afb5765` |

## Host diagnostics

The Xcode 26 SDK probe reported that the bundled `ld64.lld` could not parse the newer `libdl.tbd` architecture token; the build selected the installed Command Line Tools SDK `MacOSX26.1.sdk` and completed. `xcrun` also reported a denied cache write under the system temporary directory. These were nonfatal. The log contains 21,617 `warning:` matches, mainly generated API-link warnings; there were no Ninja failed tasks.

## Local retained evidence

The 28,937,739-byte detailed build log remains alongside the kit at `K518-source-result.KvXgYcqg/build.log` on `/Volumes/NVMe/Android17-MacBuild/K518-clean-test-20261212/`. Its SHA-256 is `ca90ffe2c31bb41ab566d65f5778cc205b2d11575883f223569a8cc9008b46e4`. The 1.2-GiB diagnostic kit remains in `K518-source-result.KvXgYcqg/kit/`. Build scratch, downloaded parts and both temporary APFS mounts were removed after verification.
