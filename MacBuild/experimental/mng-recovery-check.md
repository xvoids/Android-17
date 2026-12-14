# TEST K518 • MNG recovery preflight

Diagnostic only. This does not install system or replace the Android service.
The CLI is a separate ARM Linux test build of aosp/device/tcn/k518/manager/manager.c
at k518-a17-mng-r18-test (SHA256 35fd4817da1dcf2072eabe16432f1792dc1ddeaecf494a352ba2179cf5faa2a6).
Apply mng-recovery-check.patch beside manager.c with git apply. The test pins
the exact signed make_recovery_check.py ZIP already staged on this unit.
A regenerated ZIP needs its own verified digest. Never publish signing keys.

Cross build in Debian bookworm with arm-linux-gnueabihf-gcc 12.2.0.
Extract armhf packages libc6 and libc6-dev 2.36-9+deb12u14,
libssl-dev 3.0.20-1~deb12u2, linux-libc-dev 6.1.176-1 into sysroot.

```sh
arm-linux-gnueabihf-gcc --sysroot="$PWD/sysroot" -O2 -L"$PWD/sysroot/usr/lib/arm-linux-gnueabihf" -Wall -static -I sysroot/usr/include/arm-linux-gnueabihf -I sysroot/usr/include manager.c sysroot/usr/lib/arm-linux-gnueabihf/libcrypto.a -pthread -ldl -o android17-mng
arm-linux-gnueabihf-strip android17-mng
```

The root operator mounts cache mmcblk1p9 read-only with noload in a
private mount namespace. check-firmware checks geometry, SHA256 and idle BCB.
verify-in-recovery repeats checks, writes and verifies the 2048-byte BCB
at offset 16384 of misc, then triggers a normal reboot. Requires kernel
8800741590d442602f6d0e174835e47c7ac5b548b3ace1e84eac816788f45b24
and dual-key recovery. The host still supplies the system payload via
signed_recovery_stream.py. No Loader, no direct host BCB write.

2026-12-14 TEST: diagnostic MNG readback succeeded, recovery reported READY,
then PASS 1e28216172a0846a5a7e24137cf22a13099e086664c2d3d72add7a9a3b699142
for 116 chunks of 8 MiB. This checks transport and signature dispatch only.
Installed vendor_sepolicy.cil SHA256 838e4e1b764a5593639a87c857c4227cd5f140a094090866163936763ffacba5
differs from candidate vendor. Do not infer mixed system/vendor compatibility.

Recovery last_install recorded success (1), 137 seconds, retry 0. TEST
restarted again during the first Settings launch. The next boot opened
Settings and returned to QuickstepLauncher. Vending data inode 3156 UID
10114 unchanged. SELinux denied the shell watchdog service writes to
hardwareDog. This observation alone does not establish the reset cause.

Run sudo bash check-mng-upgrade MOUNTPOINT/system on a read-only Linux
EROFS mount. This compares specific r18 invariants and is not a full
VINTF or sepolicy compile. The installed backup a93d88d5153e7fe1876a8a530c23e63ccdaebe54c65db2984b8bdf24cac960be
passes. The candidate above passed fsck.erofs --extract but failed all five
checks. pack-system reconstructs platform CIL and the setup-lock context,
which does not also restore the manager inode label, file context, vending
seapp, signer binding or VNDK 29 mapping. Do not deploy this candidate.
Post-test factory userdata SHA-256 matched the preflight baseline.
