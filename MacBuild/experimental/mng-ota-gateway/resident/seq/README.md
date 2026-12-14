# TEST sequential MNG OTA

The frozen 2-to-3 service stops at 3. Bootstrap once on the verified v3
system via signed recovery, leaving the marker at 3. Restore the original
signed v3 inbox entry before enabling the release. The v3 digest is the
migration anchor. Never replace an unrelated job.

The existing resident init services start at boot completion. Fetch polls
up to eight times at 15-second intervals, requesting exactly the next tag
k518-test-ota-N-to-M with M=N+1. If no release exists the next boot retries.
Keep previous tags accessible for devices several releases behind.
A signed manifest binds the TEST channel, installed marker, successor and
ZIP SHA-256. Java and native code both verify. The native service retains
one previous job and stores the signed manifest alongside the pending job.
On subsequent boots it validates the previous transition against the now
installed version and signed ZIP. A mismatch stops the chain for inspection.
Interrupted staging can require manual recovery. There is no A/B fallback.
Only for TEST with the matching physical bridge, geometry and trust root.

manager.c and Fetch.java are the exact compiled sources. compile uses the
generation step from the resident baseline and the lab cross toolchain.
For standalone source inspection skip regeneration. The image scripts
are lab records using a staged old EROFS and matching block count. Check
metadata, contents and marker before signing. four/package takes certificate,
key, verified base and target SHA-256 and source version. Run in four with
old and new images. Publish only the four files under delivery after
simulation. Never publish keys, bridge or device data. The test harness
uses the local public certificate and stubs archive writes.
