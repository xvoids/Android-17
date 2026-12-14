# K518 TEST watchdog and signed inbox experiment, 2026-12-14

The vendor init service uses the shell domain. Android denied writes to the
generic proc label. The patch labels just /proc/driver/hardwareDog and
grants getattr/open/write on that type. All shell-domain processes share
that permission. SELinux remains enforcing. Strict secilc reported the same
671 neverallow locations on baseline and with the change. The existing
vendor 29 conflicts are unresolved. This is TEST-only.

Use a separate directory containing these scripts, the exact 928 MiB
baseline as old, its system/etc/selinux/plat_sepolicy.cil as plat_sepolicy.cil
and system/etc/selinux/mapping/202604.cil as mapping. Use Python 3.11+
without optimization, Linux erofs-utils 1.9.1-1. Run bash build.sh.
The checked replay produced sys SHA256
0ae6b41a10d3e354f4b77cdb1d30844573a7c151f3d9d700e3679f9f916ec06e.
Compared all files and metadata on read-only mounts. Only the CIL and
plat_sepolicy_and_mapping.sha256 contents changed. The incremental root
repair assumes the exact original inode layout. Do not generalize it.
For signing, set PYTHONPATH to MacBuild/experimental and run
python3 delta.py old sys CERT KEY using private local signing inputs.
128 blocks differ. BusyBox regular-file replay passed with trailing guard.
No power-loss rollback guarantee. Do not install on another base.

A Mac staged both signatures and package via recovery. The temporary MNG
test CLI verified the detached signature, set BCB and restarted into dual-key
recovery. Signed ZIP SHA256
a530964623bfa3497c3cd67170ee36bacb1f7a0d686c56e63dfb0e06c84366b8.
Recovery reported PASS, 67 seconds, zero retries. No Loader. After install
and on subsequent ordinary reboot, service started from init, pulse 6,
Enforcing, boot_completed=1. Settings opened in 2156 and 1570 ms and HOME
returned to Launcher3. No manual watchdog assistance after installation.
Main vending database SHA256, working data UUID and full factory userdata SHA256 matched.

## Separate host-only prototype

Apply stage-ota.patch to manager.c from k518-a17-mng-r18-test
(SHA256 35fd4817da1dcf2072eabe16432f1792dc1ddeaecf494a352ba2179cf5faa2a6).
Run bash test-stage.sh DIR_WITH_FIRMWARE_DER ZIP DETACHED_SIGNATURE on Mac.
The existing UID 1000 socket operation INSTALL with product firmware stages
a signed ZIP in the manager state directory. Success means queued only.
CLI tests cover valid, altered and duplicate packages. No reboot, recovery
CMS verification, anti-rollback or consumption in this prototype. Not deployed.
Recovery /data maps to factory userdata. Never use it to deliver updates.
Android /cache is tmpfs. Physical cache is read-only under Android.
