# TEST K518 Android 17 — local MNG signed delta trial

Experimental component alongside the stock r18 control service. Not an APK,
not a replacement for the resident socket service. A one-time provisioning
session uses adb in Android and recovery. Stock recovery and both trusted
certificates are unchanged. Physical cache is read-only in Android. The signed
bridge in cache is separate from the update payload in the working data inbox.
No Loader. No change to boot, vendor1, installed watchdog policy or factory data.

## Reproduction on the exact TEST baseline only

* Apply manager.patch to manager.c from k518-a17-mng-r18-test
  (SHA256 35fd4817da1dcf2072eabe16432f1792dc1ddeaecf494a352ba2179cf5faa2a6).
  Debian bookworm arm-linux-gnueabihf-gcc 12.2, armhf libc6 and libc6-dev
  2.36-9+deb12u14, libssl-dev 3.0.20-1~deb12u2, linux-libc-dev 6.1.176-1.
  cross reads source from stdin, writes ELF to stdout, expects ~/mng-check/sysroot.
  Use separate scratch subdirectories for manager and verifier. For verify.c
  generate pin.h with xxd -i -n pin firmware-public.der from the public key in
  /system_ext/etc/android17-mng/firmware. Prepend that header in place of its
  include. Never ship signing credentials. Build both statically.
* Baseline is exactly the first 928 MiB of Android system (see delta.py).
  On Linux erofs-utils 1.9.1-1 use pack.py then build (paths in build and
  verify refer to a temporary isolated build directory with extracted tools).
  Compare read-only mounted file hashes and metadata before signing.
  Only system/etc/k518-mng-version was added, mode 0644 system_file.
  Delta touches 18 x 4096 bytes, writes superblock last. Not power-loss atomic.
  Use Python without -O. delta.py old new CERT KEY and bridge.py CERT KEY
  create independent pairs. Run verify-package.py ZIP SIG CERT for each.
* One-time provisioning on identified TEST only. Confirm all geometry and
  backup before use. provision copies the component and package from
  /data/local/tmp/mng14. stage is for recovery only, placing bridge.zip and
  signature in physical cache. check validates both detached signatures,
  boot message idle and device configuration. arm is a one-shot delayed
  test harness set up via adb after copying launch into that temporary
  directory. Check all hashes including the executable before use.
* After the local delay, launch runs entirely on device. Recovery verifies
  bridge CMS. The bridge mounts the 2293760-sector tail of recovery p11
  read-only with noload, checks UUID, copies the inbox into tmpfs and
  detaches the loop before validating the inner detached RSA/SHA256 signature.
  The inner ZIP also has a CMS footer checked separately on the host.
  Recovery never uses its /data for the inbox. Its /data maps to factory data.
  Do not deploy as general OTA. The installed bridge trusts the firmware key
  to authorize executable code. No general rollback index or A/B fallback.
  Repeat delivery, resident scheduling and management UI remain separate work.

The test payload is a real signed 18-block EROFS delta adding a version marker,
not a full release. It was preloaded with the initial MNG component. The
resident r18 process still runs the original code. This verifies autonomous
execution after provisioning, not a second standalone start from the UI.
The test lock run.log and installed marker prevent the harness from launching
the same job twice. Do not remove the marker to force replay.
