# Android 17 K518 MNG r18 Mac package — 2026-12-11

## Result

On Apple Silicon, the native AOSP `system.img` and `vendor.img` outputs were
packaged with the accepted Android17_MNG r18 inputs into a four-image TEST
restore kit. The offline checks in `MacBuild/pack-test-kit` completed with exit
code 0. `checkvintf` returned `COMPATIBLE`. The kit is available at
`/Volumes/NVMe/Android17-MacBuild/K518-MNG-R18-Mac-kit`; every entry in its
`SHA256SUMS` was checked after copying to the SMB volume and matches the local
APFS build output.

This verifies the Mac build and package path using the prepared source kit. It
does not claim a new clean-clone reproduction, TEST flash, device boot, or
runtime validation of MNG services.

## Inputs and provenance

- Latest published source kit used by the build process: GitHub release
  `k518-source-kit-c02-lzma` (published 2026-12-04 23:25:16Z), 21,085,945,415
  bytes of platform parts. The local 40-entry SHA-256 manifest was verified
  against every part; manifest SHA-256:
  `5cb1bf087aeddd0877027c525437cb231aa9bc2557e4ccd7b6d31c9b2d5b7843`.
  The release points to port commit `587fda1e95e9a8b3b94313b5fd1f609995ad1104`.
- Accepted Android17_MNG r18 source commit:
  `c16db4e2af34b27afdffe38fe3bea816c13ba2d2`.
- Port checkout used for packaging began at `1feaa5013d8af66d687e583923c3b21f079a7476`;
  this report and the policy packaging changes are the follow-up changes to that
  checkout.
- Build used native Darwin ARM64 tools. The APEX activation path was the
  experimental C11 implementation (`K518_EXPERIMENTAL_C11_APEX=1`); the final
  compatibility result came from AOSP `checkvintf`.

## Policy handling and limits

The source-built base `plat_sepolicy.cil` had SHA-256
`e7faa00663db62c1b8dc7f26f870aea1eeffb50a0a41c344358c65461126a87c`. Applying
the version- and hash-pinned textual transform in `MacBuild/mng-r18-policy-cil.patch`
produced the exact accepted r18 platform CIL, SHA-256
`49e18d85f62fd69416a2927d9eb756eb086bf4f674690a43859d38829e6e1`.
The stored zero-context unified patch has SHA-256
`98f30928d94b0b2b157057fcd74aa030d35544e5b8cef0bac6be4773d040c644`; applying
it to the pinned baseline reproduces that accepted CIL hash byte for byte.

The original `qw1_tablet.te` source was not present in the published source
history. Therefore this is a reproducible transformation of generated CIL,
not recovery of the original TE source. The build also adds only the accepted
r18 `/data/tabletSetup\.lock` mapping to platform file contexts. Base and
result hashes are pinned in `MacBuild/pack-system`; unexpected inputs stop the
package rather than applying a stale transformation.

`check-mng-policy-presence` passed. This check confirms required MNG CIL types
and the setup-lock context, but it does not compile the policy or establish
that all access rules pass strict `neverallow` checks. Prior diagnostics against
the accepted r18 policy recorded 671 `neverallow` findings, compared with 666
in the unmodified candidate; eight were r18-only findings involving MNG or
tablet types. Those findings were not waived or resolved by this packaging
change. A policy-source audit and strict-policy resolution remain open.

## Image and layout checks

| Image | Bytes | SHA-256 |
| --- | ---: | --- |
| `boot.img` | 33,554,432 | `d07ad9e3f167dcd4f3fddd4bf68945f8b71cfc039ff601720f980e8cb5b9018b` |
| `system.img` | 973,078,528 | `b67febe0b1b36a2464bbd7be2ce35370434829cc41f2106ebb837401bf647018` |
| `vendor1-prefix.img` | 234,881,024 | `b93582be3b707c23b1c15734ec1f506c93eedc453b16a7bcd2b38978a669b01a` |
| `resource.img` | 16,777,216 | `31364022c5c00f7930cdb01c10bdb19e6256b621ec46dff9fa5f6685da7d39e0` |

`k518-restore --check` and the package SHA-256 manifest both passed. The system
image fits its 928 MiB extent; vendor1 fits its 224 MiB extent. Recorded Linux
LBA ranges are system `[745472,2646016)` and vendor1 `[5562368,6021120)`. The
protected ranges remain `/data` `[2646016,4939776)` and factory userdata
`[6041600,30535680)`; neither image overlaps either protected range.

VINTF result: `COMPATIBLE`. The output contains the existing warning that both
the device manifest and kernel release omit a kernel FCM version. This warning
was not changed by the package work.

## Files changed for reproducible packaging

- `MacBuild/pack-system` pins the r18 CIL and file-context transformations to
  exact baseline/result hashes.
- `MacBuild/experimental/pack/overlay-tar.c` replaces those two existing
  archive members while preserving their archive metadata and SELinux labels.
- `MacBuild/pack-test-kit` passes the selected MNG commit into the pack step.

No eMMC write was performed.
