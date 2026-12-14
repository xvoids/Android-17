# TEST MNG v5

Only the marker and the HTTPS fetcher change. First check 15 seconds after
boot completion, then wait 60 seconds after a missing release or selected
transient network failure, with no attempt limit while running. Requests
never overlap. Signature errors and uncertain local delivery stop the loop.
A signed next release can reboot the tablet during use. TEST only.
The v4 native verifier, bridge and recovery are unchanged.
Use the parent lab workflow with the verified v4 EROFS base, 236119 blocks.
Run bash compile, stage old in the lab VM, bash image, compare all metadata
and hashes, then bash package CERT KEY BASE_SHA256 TARGET_SHA256 4.
Never upload private inputs. Publish only the four files in delivery.
