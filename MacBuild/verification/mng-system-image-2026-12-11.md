# MNG files in the native system image (2026-12-11)

The resumed native macOS build reached the system image file-list comparison.
It failed because the K518 MNG services, trust profiles, Tablet Client boot
service and verifier were present in the Make product but absent from the
handwritten `aosp_system_image` Soong dependency list. The check was not
disabled.

`prepare-mng-system-image` converts the trust profile copies into `prebuilt_etc`
modules, adds the service dependencies under a K518-only Soong configuration,
and describes the source-built verifier as an installed `dex_import` with
preoptimization disabled. Disabling preoptimization is necessary to preserve
the exact verified JAR bytes. The accompanying Soong patch exposes the normal
`dex_preopt` properties to `dex_import`; an initial attempt to define a
`prebuilt_framework` module was rejected by Soong's neverallow rule.

Shell syntax and a fixture generated from the actual MNG trust manifest were
checked locally. The resumed build accepted the Soong definitions and passed
`system_intermediates/file_diff.timestamp`. Its installed verifier intermediate
matched the input byte for byte, SHA-256
`f0a661fee7045b7301507c2a827fe54fc343fa58d9fa7411b56fe3fb5318224d`.

The resumed build is still running; this does not establish that the image,
VINTF, or clean standalone build has passed. No device was flashed. The build
remains diagnostic and production release gates remain in place.

Later, ELF validation of the source-built Tablet Client setup binary reported
its `liblog.so` dependency missing from the module description. `llvm-readobj`
confirmed the dependency; declaring `shared_libs: ["liblog"]` allowed the same
`check_elf_file` command to pass with ELF checking still enabled. A complete
resumed build subsequently passed the ELF check in the build graph, and the
incremental native `systemimage vendorimage checkvintf aprotoc simg2img` build
completed with exit code 0. `checkvintf` here names a host-tool build target;
its successful compilation alone is not a VINTF compatibility result.

Packaging produced a 973,078,528-byte system extent and a 234,881,024-byte
vendor1 prefix. The checked write ranges do not intersect `/data` or factory
userdata. The package check then stopped on `Missing MNG SELinux type:
android17_mng`. The source recipe therefore remains incomplete; the packaging
operation did not produce an accepted installation kit. The temporary packed
outputs were discarded by the existing failure cleanup. Independent VINTF
testing and source-policy integration remain outstanding.

A separate diagnostic activated 44 APEXes from the built system and checked
the built vendor against the built system VINTF files, after adding the two
K518 compatibility fragments normally included by `pack-system`. With the
built 5.10.275 kernel configuration, `checkvintf --check-compat` returned
`COMPATIBLE`, exit 0. The sanitized log is
`vintf-mng-overlay-2026-12-11.log`. This uses staged directories and an
experimental C11 APEX activator, not extracted final packed images; the latter
check remains blocked by the missing MNG policy. A preliminary check without
the two K518 fragments correctly reported incompatibility and is not an
assessment of the intended packed image.

The newly generated platform CIL was compared with the earlier Linux
source-candidate baseline reconstructed by reversing the previously recorded
r18 policy diff. They are byte-identical, SHA-256
`e7faa00663db62c1b8dc7f26f870aea1eeffb50a0a41c344358c65461126a87c`.
Consequently, the missing MNG policy is shared by the source recipes and is
not specific to macOS. The accepted r18 policy cannot be substituted as a
generated binary while claiming a source-only build; reconstructing and
validating the source rules, including their neverallow interactions, remains
necessary.
