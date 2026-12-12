# Native VNDK 29 in the K518 EROFS system image

The native macOS packer replaced the VNDK 29 APEX in the AOSP image and
preserved the existing archive entry metadata. The rebuilt EROFS image
contains the exact signed candidate APEX. Its device compatibility matrix
is byte-identical to MNG r18 after restoring the SELinux 29.0 declaration.
Without that declaration checkvintf returned INCOMPATIBLE.

The image-level VINTF checker returned COMPATIBLE with the reference
MNG r18 vendor1 and the K518 5.10.275 kernel configuration. The validated
Loader ranges were 928 MiB for system and 224 MiB for vendor1. The checks
reported both protected ranges outside the writes.

- system SHA-256: 4bec4374f97376f382871d720ef44666d3556f9e9e7fb6a1a27bf5dd1fe23a2d
- reference vendor1 SHA-256: a0e465dbbfff2d1c61b49e0367ec29e9bc913e63a5e68a555b6260042cb71e9c

The APEX is test-signed. This validation used an existing build tree and
does not establish the result of a clean build or runtime activation.
