# Native Mac K518 build result — 2026-12-12

## Status

A complete **diagnostic source build** finished on native Apple Silicon macOS from a fresh workspace using the published K518 source kit and the K518 port. The build used Android17_MNG r18 (commit c16db4e2af34b27afdffe38fe3bea816c13ba2d2). The generated installation kit remains **TEST-ONLY**; nothing was flashed to TEST.

The source-input diagnostic reported exactly one unresolved input: the board config declares com.android.vndk.v29 as a prebuilt_apex from device/tcn/k518/com.android.vndk.v29.apex. This is not a source-built input, so it blocks an accepted source-only release. The log also states that MNG policy presence checks passed, while strict policy compilation and access checks remain required. Do not treat those checks as complete.

## Reproducible inputs

- Port revision: 5fcf55af3c441d7441debb336af856fee404b607 (fix/k518-thin-archive-tests).
- Reproduction command in an empty directory (diagnostic candidate mode): `gh api -H 'Accept: application/vnd.github.raw+json' 'repos/xvoids/Android-17/contents/build-test-macos.sh?ref=fix/k518-thin-archive-tests' > build-test-macos.sh && K518_SOURCE_BRANCH=fix/k518-thin-archive-tests K518_SOURCE_KIT_CANDIDATE=1 bash build-test-macos.sh --color`.
- Source kit: k518-source-kit-c02-lzma, 40 archive parts; total 21,085,945,415 bytes; every part was checked against the published SHA-256 manifest.
- Native host: Darwin ARM64; Android target: aosp_arm-userdebug.
- Kernel: K518 Linux 5.10.275.
- Full platform graph: 138,776/138,776 tasks.
- MNG r18 CIL and setup-lock context hashes were checked by the build. The MNG installer input was verified at commit c16db4e2af34b27afdffe38fe3bea816c13ba2d2, SHA-256 4c996446cca37bd4174c1654f226015b00d838f471f86bd79c3bdf8f511b89d5.
- Tablet Client package provenance is recorded in reports/tablet-package.json.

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

The graph passed the thin-archive scan: 170 Darwin archives and 1,550 Android archives.

## Validation

- APEX activation: 44.
- The successful Soong graph ran the generic `apex_sepolicy_tests` actions (tasks 138232–138279). This confirms those graph actions completed, not that custom MNG service access rules passed a dedicated policy/access audit; that remains open.
- Rechecking the retained kit on 2026-12-12: every `SHA256SUMS` entry passed and `./tools/k518-restore --check` passed.
- checkvintf --check-compat: COMPATIBLE. The output contains a warning because the device manifest and kernel release do not specify a kernel FCM version.
- Installer check ./tools/k518-restore --check: passed for all package files.
- All entries in SHA256SUMS passed a fresh check after the build.
- Package sizes: boot 33,554,432 bytes; resource 16,777,216 bytes; system 973,078,528 bytes; vendor1-prefix 234,881,024 bytes.
- The SHA-256 of the package SHA256SUMS file is 9eac8241c40d2e7a94fc2e2a8b29d88a9c174fe90e5171d2694bca571c9df823.

Image SHA-256:

| Image | SHA-256 |
| --- | --- |
| boot.img | d07ad9e3f167dcd4f3fddd4bf68945f8b71cfc039ff601720f980e8cb5b9018b |
| resource.img | 31364022c5c00f7930cdb01c10bdb19e6256b621ec46dff9fa5f6685da7d39e0 |
| system.img | 88398b8859eed5600906a01f389436fa2cd7535ce3cbd472b9342e3636efb88d |
| vendor1-prefix.img | f0d66214908f161f7e07dded30836ca0843938d4c282bbb989b2e1c28afb5765 |

## Host diagnostics

The Xcode 26 SDK probe reported that the bundled ld64.lld could not parse the newer libdl.tbd architecture token; the build selected the installed Command Line Tools SDK MacOSX26.1.sdk and completed. xcrun also reported a denied cache write under the system temporary directory. These were nonfatal. The log contains 21,617 warning: matches, mainly generated API-link warnings; there were no Ninja failed tasks.

## Local retained evidence

The 29,338,121-byte detailed build log remains alongside the kit at K518-source-result.KvXgYcqg/build.log on /Volumes/NVMe/Android17-MacBuild/K518-clean-test-20261212/. Its SHA-256 is ca90ffe2c31bb41ab566d65f5778cc205b2d11575883f223569a8cc9008b46e4. The installation kit remains in K518-source-result.KvXgYcqg/kit/. Temporary build scratch, downloaded source parts, and both temporary APFS mounts were removed after verification.


## Remaining source-only blocker

The follow-up feasibility review found no public manifest for the snapshot's stated `qt-gsi-release` branch. The nearest public `android10-gsi` tree uses x86-only host detection and Darwin x86 prebuilts, so it cannot produce a native Apple Silicon VNDK v29 snapshot without a host port. No replacement was built or substituted. Details and the required verification sequence are in [VNDK v29 native macOS feasibility](../verification/vndk29-native-macos-feasibility-2026-12-12.md).

## Follow-up: standalone TEST preparation

On 2026-12-12, the release-backed standalone TEST service-preparation path was corrected to call the authenticated source-built Tablet Client preparation when no prepared client directory is supplied. This ensures the resulting board tree contains the installer, its verifier JAR, and the selected MNG commit provenance required by image packaging.

The updated script was syntax-checked and exercised on the connected NVMe using an empty temporary K518 board fixture and the previously source-built, signed Tablet Client r18 input. It fetched the UART and Tablet Client source revisions, verified the installer against MNG commit `c16db4e2af34b27afdffe38fe3bea816c13ba2d2` and SHA-256 `4c996446cca37bd4174c1654f226015b00d838f471f86bd79c3bdf8f511b89d5`, and produced the required installer, verifier JAR, MNG commit record, and service build files. Temporary fixture files were removed after the check. This validates the standalone preparation path; it does not close the VNDK source-only blocker or constitute a new full image build.
