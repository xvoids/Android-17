# K518 TEST — resident MNG OTA 2 to 3

The system_ext init file now owns two MNG services. The existing r18
control socket and app services are retained. The firmware service uses
an ARM build from the same manager source and a separate local socket.
A shell-UID app_process runs the HTTPS downloader from read-only system_ext.
The root service independently checks the signed manifest, digest, signature,
installed marker, old signed job, geometry and idle BCB. Only the exact
TEST 2 to 3 path is supported. It is not a fleet rollout or a general
version scheduler. No change to boot, recovery, vendor or partition table.

The system image includes the pinned bridge previously installed on physical
cache. Android does not need to mount that cache for the resident service.
Recovery validates its own physical copy and the staged payload. It reads
the working inbox via a read-only loop and never uses factory /data.
A matching physical bridge is a prerequisite. Do not deploy on other boards.
No protection against power loss during in-place writes. Keep backups.

Wi-Fi: label only /module/firmware_class/parameters/path on sysfs and allow
init to set the path before loading rtw88. Previously the path stayed blank.
The original file metadata is retained. SELinux remains enforcing.
Policy was compiled with the device's secilc -N; strict neverallow compliance
is not established. Treat this as a test-only image.

Build against the previous live/manager.c and live/Fetch.java, using the
cross environment described there. Retain the intermediate bootstrap and
fix sequence for exact EROFS layout. Inputs plat, map, prop, mng.rc, fc are
respectively the OTA2 platform policy, mapping/202604.cil, system_ext property
contexts, original MNG init file and platform file contexts. candidate is
plat concatenated with ota.cil. Use the same signed bridge bytes as live.
The scripts record lab paths; they are not a standalone flasher.
