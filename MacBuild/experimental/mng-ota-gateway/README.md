# K518 TEST — inactive MNG OTA integration draft

Apply integration.patch at xvoids/Android-17 c16db4e2af34b27afdffe38fe3bea816c13ba2d2.
This draft is not installed. Do not enable the boot receiver on TEST.
The current TEST has tmpfs /cache and a separate read-only physical cache.
The standard RecoverySystem.installPackage call still needs qualification:
verify that the service sees the signed bridge persistently and understands
the K518 misc layout. No boot image, BCB or SELinux changes in this patch.
The previous local trial left pending.zip present. The receiver deliberately
returns busy on duplicates. Reconcile a verified successful prior job before
deploying; never delete an unconfirmed pending package. No automatic retry.

The read-only firmware.url profile specifies an HTTPS base without credentials,
query or fragment. No endpoint or GitHub credentials are bundled. On boot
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
methods only. No Android framework compilation, actual network fetch, on-device
socket test or autonomous installation in this run.
