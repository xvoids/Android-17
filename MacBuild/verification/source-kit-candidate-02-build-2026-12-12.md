# Source-kit candidate Android 17 build on Mac — 2026-12-12

## Result

A native macOS ARM64 build completed from the K518 Android 17 source tree with the accepted MNG r18 packaging transform. The build was resumed from a preserved `out-macbuild` state after an interruption; this is **not** a fresh clean-clone build and does not prove a clean-room bootstrap. The source-kit candidate is still unverified as a complete, independently reproducible source set, so the resulting kit is diagnostic only and must not be treated as an accepted release.

The run used port revision `b76286e7f6ff1c8b13229655fb685c500f84d8ce` (PR #20 head), Android 17, `aosp_arm-userdebug`, ARMv7-a-neon, host Darwin ARM64. The native `macbuild test-images` action requested `systemimage vendorimage checkvintf aprotoc simg2img`. Ninja completed all 29,777 remaining actions and exited 0 at 2026-12-12 01:56 MSK. The log is 28,874,350 bytes.

There were non-fatal toolchain diagnostics early in the run: Xcode's `libdl.tbd` was rejected by `ld64.lld`, and `xcrun` could not create a cache file under the host's default temporary path. The build selected the CommandLineTools macOS SDK and completed successfully. The complete compiler/build output is retained with the TEST-only result on the Mac/NVMe workspace; it is not included in Git.

## Packaging and validation

The K518 package verifier returned `COMPATIBLE` from the offline VINTF checker. It warned that neither the device manifest nor the kernel release declares a kernel FCM version. K518 VINTF fragments matched build inputs. Boot/system/vendor/resource sizes fit the configured Loader extents. The verifier confirmed the protected Linux `/data` and factory-userdata LBA ranges are outside the packaged system and vendor write ranges.

The package self-check `k518-restore --check` passed, and all entries in `SHA256SUMS` passed a second verification after transfer to the result directory. The r18 platform CIL and setup-lock file-context hashes matched their pinned expected values. The package check explicitly says policy compilation and access checks are still required; this run does not resolve the previously documented strict SELinux findings or establish device boot/runtime behavior. No image was flashed to TEST.

## Image checksums

SHA-256 of packaged files:

| Image | Bytes | SHA-256 |
|---|---:|---|
| `boot.img` | 33,554,432 | `d07ad9e3f167dcd4f3fddd4bf68945f8b71cfc039ff601720f980e8cb5b9018b` |
| `resource.img` | 16,777,216 | `31364022c5c00f7930cdb01c10bdb19e6256b621ec46dff9fa5f6685da7d39e0` |
| `system.img` | 973,078,528 | `1747f97b0bd49d57ca3b122631565a630b8516a9e8bf08ade5d4edbe3166b465` |
| `vendor1-prefix.img` | 234,881,024 | `61241645a60896879a61450f10da26e4555acbc78fd97df840b7b59ef15961ba` |

The kit contains `TEST-ONLY.txt` and is not an official installable release. To promote it, first verify the source kit is complete from a clean clone, perform the remaining policy checks, and validate the device boot path.

PR: https://github.com/xvoids/Android-17/pull/20
