# TEST 2026-12-14 — preflight only

Stock MNG is still r18, marker mng-ota-1. No BCB or firmware operation.
The boot log showed rtw_8723ds request for rtw88/rtw8723d_fw.bin failed (-2).
The firmware_class path was empty despite k518-wifi.rc. Restoring it to
/system/etc/k518-wifi then binding the unbound SDIO 024C:D723 function
mmc2:0001:1 to rtw_8723ds loaded firmware 48.0.0. wlan0 associated and
DNS and internet worked. This is a runtime fix, investigate init ordering
and path resets before claiming survival across boot.

cache-check.sh is the tested one-boot diagnostic. A read-only noload mount
of Android p9 confirmed the original physical bridge and signature. Copying
only those pinned files into tmpfs allowed identical paths and bytes as seen
through /proc/<system_server pid>/root. This does not test SELinux access
as system_server. Physical cache is unchanged. For production package the
pinned pair as system assets and populate tmpfs at init; never substitute
a writable physical cache. Verify actual recovery handoff and approved BCB
layout first. No command to initiate recovery in the diagnostic.

For the next signed fixture use mng-local-ota/root.py, verify, simulate.py,
verify-package.py and make_recovery_install.py alongside these scripts.
Use the previous verified 928 MiB output as old. Run pack.py, build in
isolated Linux scratch as before, export sys as new. Compare all metadata
and hashes. Only /system/etc/k518-mng-version changed. Run bash package.sh
CERT KEY on Mac with protected signing inputs. Never store private keys here.
Tested 18 changed blocks, full byte comparison with trailing guard PASS,
output 640d7b4b887861e785872fd07a444361961546e8e5003921b2c152a3c2ede037.
ZIP 6bdb85a27ad15e08f8c65f54ff79373061ba7206caa60b7283e42598fdf5cd2d.
CMS, detached RSA, signed manifest and host staging passed. No endpoint
configured, no device fetch or OTA. Prior pending pair preserved.
