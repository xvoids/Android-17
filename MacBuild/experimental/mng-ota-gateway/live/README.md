# TEST K518 OTA 1 to 2 — one-shot integration

The resident Android service r18 remains installed. This is a separate ARM
build of the patched MNG source with an install-ota2 entry point plus the
gateway Java download and verification methods compiled as a standalone DEX.
It does not exercise the system_server broadcast receiver, automatic boot
trigger or its SELinux domain. The released delta requires the exact unmodified
OTA1 baseline. Do not claim that this replaces r18 or handles a third update.

Use c16db4e2af34b27afdffe38fe3bea816c13ba2d2 with the parent integration.patch.
Place patched manager.c and K518ManagerGateway.java in the parent directory.
Generate the adjacent mng-local-ota/manager.c by applying its manager.patch
to the unmodified base manager. The script below uses the tested local layout
where that directory is ../../autonomous, with its cross script.
Run bash build on macOS with the referenced Android build tools, JDK and
the Debian armhf sysroot specified in the earlier report. Compiler warnings
about static glibc resolver calls apply. Network requests run in Android Java.
The build contains no private keys or network credentials.

One-time provisioning on verified TEST only. Never run on another unit.
The install script copies only the ARM binary, DEX, run and SHA256SUMS from
the temporary directory after transfer. Verify checksums against the host.
The schedule script is a run-specific record, pinned to the original boot ID.
It starts the local task with a delay and closes the host session. The actual
download is not pre-staged. The device reads the original signed cache bridge
via a temporary read-only noload mount. The installer uses the existing verified
K518 BCB protocol and recovery bridge. Do not repeat this on another layout.
The only OTA payload is the signed version marker delta. A power cut during
in-place writes is not recoverable by the software rollback check.
