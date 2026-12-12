# Native vendor1 coverage compared with MNG r18

The Mac-built generic vendor filesystem passed e2fsck and was padded to
234881024 bytes. Its manifest declares SELinux 202604 and the extracted
MNG r18 reference vendor declares 29.0. The archive inventories contain
123 and 1306 entries respectively, with 1251 paths unique to the reference.
The generic build provides graphics allocator/composer, OMX and the K518
thermal service. Reference paths absent from it include the audio,
Bluetooth, camera, Wi-Fi, hostapd, and wpa_supplicant vendor executables.
An image-level VINTF pass alone cannot establish MNG r18 feature coverage.

Native vendor1 SHA-256:
61241645a60896879a61450f10da26e4555acbc78fd97df840b7b59ef15961ba

When copying the filesystem image from a mounted APFS image to SMB,
Darwin cp -c failed while copying host extended attributes. cp -X succeeded.
This changes only the host container file copy, preserving the ext4 bytes.

## Native image pair verification

The full image-level checkvintf returned COMPATIBLE with this native vendor1,
the rebuilt native VNDK EROFS system, and the K518 5.10.275 kernel config.
System SHA-256: 4bec4374f97376f382871d720ef44666d3556f9e9e7fb6a1a27bf5dd1fe23a2d.
The vendor coverage gaps recorded above remain open.
