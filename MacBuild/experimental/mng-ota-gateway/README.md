# K518 TEST — inactive MNG OTA integration draft

Apply integration.patch at xvoids/Android-17 c16db4e2af34b27afdffe38fe3bea816c13ba2d2.
This draft is not installed. Do not enable the boot receiver on TEST.
The current TEST has tmpfs /cache and a separate read-only physical cache.
The standard RecoverySystem.installPackage call still needs qualification:
verify that the service sees the signed bridge persistently and understands
the K518 misc layout. No boot image, BCB or SELinux changes in this patch.
The gateway requires an exact bridge hash and valid detached signature before staging.
For the TEST 1 -> 2 migration only, the manager archives the previous signed ZIP and
signature under completed-1.* when the installed marker and both payload hashes match
the recorded run. Unknown jobs and duplicates remain busy. An interrupted replacement
can still require manual reconciliation. No automatic retry.
Optional host test arguments after DER ZIP SIG are PREVIOUS_ZIP PREVIOUS_SIG BRIDGE_ZIP
(with adjacent .sig). Verified on Mac with the two TEST fixtures and original bridge.
No new device run. The signed OTA 2 delta only changes the marker, so cannot provision
the resident updater. A separate integrated system deployment is required first.

The built-in HTTPS base is github.com/xvoids/Android-17/releases/download/
with tag k518-test-ota-N-to-(N+1) derived from the exact installed marker.
Allow one HTTPS redirect to release-assets.githubusercontent.com only.
No credentials required. Do not select arbitrary latest releases. On boot
with the platform readiness gate enabled the gateway requests manifest,
manifest.sig, update.zip, update.zip.sig. Manifest is ASCII LF terminated:
K518-TEST-17, current marker (e.g. mng-ota-1), next integer (2), lowercase
SHA-256 of ZIP, one field per line. Both signatures RSA-2048 SHA-256 detached,
using the installed firmware public key. Serve only signed TEST releases.
The gateway validates target and version, then passes the pair over MNG2.
Native MNG checks the package signature before committing signature then ZIP.
The recovery bridge rechecks the ZIP signature. Payload must enforce its own
base and partition checks. Do not enable without approved recovery handoff,
a trusted endpoint, post-install reconciliation and a controlled maintenance window.

For host checks copy patched manager.c and K518ManagerGateway.java beside
test.sh. On Mac with Homebrew OpenSSL and JDK run bash test.sh DER ZIP SIG.
Passed with the prior signed TEST fixture. C host CLI and extracted Java
methods only. Public release k518-test-ota-1-to-2 checked anonymously against all four files.
On TEST over Wi-Fi the extracted Java downloader/validator ran via app_process
started by ADB, D8 min API 35. Using the installed firmware public key it
verified the signed manifest, SHA256 and detached ZIP signature in memory
(106333 bytes). No Android framework compilation, on-device socket handoff
or autonomous installation in this run. Earlier next/NOTES.md predates this test.
