# Firmware public key check

On 2026-12-14 the existing manager.c verify function accepted a SHA-256 signature made with the recovery signing key and rejected a modified test message. The test used the DER public key in MacBuild/experimental/k518-firmware-public.der, SHA-256 f8db3d2bf1bd483c95ab9c82927267d5560ad58df7bfc9f1f375ed870378833f. The manager was built as a host test with MNG_HOST_TEST and TRUST pointing to the fixture. This does not test the recovery ZIP signature, a firmware installer, or deployment to TEST.

On TEST, a temporary statically linked ARM build of the experimental manager accepted the signed diagnostic ZIP (exit 0) and rejected the same ZIP after modification (exit 65). Temporary TEST files were removed. The installed manager and firmware were unchanged.

A temporary ARM build of mng-signed-recovery.patch passed check-firmware on TEST with the signed diagnostic recovery ZIP and a temporarily supplied public key. Cache was mounted read-only and the signature supplied in a private mount namespace. No BCB write was issued. Temporary files were removed.

The host replay test was rerun on the 928 MiB baseline and candidate. It rejected a tampered signed manifest, repaired an interrupted chunk on resume, verified idempotent retry and preserved a 64 KiB guard after the image. No device block was written.

The corrected 928 MiB system image SHA-256 c5205e7e9400eb5bd69f0b7b02e0fcdd684fce7c98ae8fd12a90bca85f93ed5d passed the host replay test against the saved working system. The test rejected a modified manifest, repaired an interrupted chunk and preserved the guard beyond the image. TEST was not flashed.

The recovery installer draft ran on a Linux regular-file fixture with BusyBox 1.35. Device geometry checks and paths were adapted for the fixture. The corrected image SHA-256 verified before and after the 928 MiB write, and a guard following the image remained intact. This is not a TEST installation or a test of recovery failure handling. Fixture files were removed.

In the adapted Linux regular-file recovery fixture, a 928 MiB image with an incorrect SHA-256 was rejected before the target file was modified. Temporary fixture files were removed.

After staging the signed candidate via recovery, Android logged repeated k518watchdog service failures and SELinux denials for shell writing /proc/driver/hardwareDog. A single write from u:r:su:s0 succeeded. The cause of spontaneous reboots is not established by this observation.

INCIDENT 2026-12-14: after recovery installation readback passed, TEST failed to start. During Loader rollback an incorrect Linux LBA 745472 was used instead of Loader LBA 737280. This overwrote the first 8192 sectors of working /data. The correct system range was subsequently written and read back with SHA-256 a93d88d5153e7fe1876a8a530c23e63ccdaebe54c65db2984b8bdf24cac960be. The overwritten data prefix was saved, then restored from the earlier verity backup. The resulting full data snapshot was saved. Offline e2fsck on a separate copy repaired filesystem errors and reconnected 15 objects to lost+found. The repaired image was written to Loader LBA 2637824 and read back with SHA-256 d9ac51d8a064096085d27e1d83e63182fb85969a21f5d7793a0495a4fb0c509c. Original and repaired snapshots are retained on NAS, excluded from Git. TEST subsequently appeared as ADB unauthorized. Data integrity is not established. Factory userdata was not targeted by these writes.

Recovery follow-up 2026-12-14: the mixed-age filesystem after repair stalled at 40%. ADB authorization remained unavailable. An additional full snapshot was saved before rolling working data back to the 09:10 verity backup with updated ADB public key. Matched the ext4 UUID, label and size on device, Loader layout digest, capacity and first 128 factory sectors. Wrote only working data (Loader LBA 2637824, 2293760 sectors). Full readback matched byte for byte. After reset at 12:46:23 MSK USB returned as AOSP on ARM32, ADB unauthorized at +80s. Neither desktop nor full factory digest verified at this checkpoint. Later changes are not guaranteed recovered. Keep snapshots private. Do not treat this as successful OTA acceptance.
