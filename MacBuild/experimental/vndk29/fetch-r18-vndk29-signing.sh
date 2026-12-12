#!/bin/bash
# Fetch the published AOSP development signing inputs matching K518 r18.
set -euo pipefail
[[ $# == 1 && -d $1 ]] || { echo "usage: $0 EXISTING_OUTPUT_PARENT" >&2; exit 2; }
umask 077
parent=$(cd "$1" && pwd -P)
work=$(mktemp -d "$parent/.vndk29-signing.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
base=https://android.googlesource.com/platform/packages/modules/vndk/+/2e2799dd657d16d4456be0674c21784be9114141/apex
cd "$work"
for extension in pem pk8 pubkey x509.pem; do
    name="com.android.vndk.v29.$extension"
    curl -fsSL --retry 3 "$base/$name?format=TEXT" | base64 -D > "$name"
done
printf '%s\n' \
    '87c55ff1d59902da389f20db04d055e0dd7749aa1c3beab0d503d4893c0a8883  com.android.vndk.v29.pem' \
    '9c25da826d0081c8ad9a4835614bfabdcf99dbafdba9e1be750e204e1dce9962  com.android.vndk.v29.pk8' \
    '9dc2fd70ead4839bf77ab02ee00ee577c901ec836ea11259d44a2ab59c0dc8d8  com.android.vndk.v29.pubkey' \
    '4f6f9775e7e2690ff324d1321bc5b4604c22add447fb4cbb0b4097aa60c60ed2  com.android.vndk.v29.x509.pem' |
    shasum -a 256 -c >&2
trap - EXIT
printf '%s\n' "$work"
