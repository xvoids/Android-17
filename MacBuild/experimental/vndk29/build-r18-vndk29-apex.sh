#!/bin/bash
# Package freshly built K518 VNDK libraries using the AOSP identity in MNG r18.
set -euo pipefail

if [[ $# != 5 ]]; then
    echo "Usage: $0 AOSP HOST_OUT SOONG_OUT COMPILER_RT_OUT NEW_OUTPUT_APEX" >&2
    exit 2
fi
here=$(cd "$(dirname "$0")" && pwd -P)
parent=$(cd "$(dirname "$5")" && pwd -P)
output="$parent/$(basename "$5")"
[[ ! -e $output && ! -L $output ]]
work=$(mktemp -d "$parent/.vndk29-r18.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT
export TMPDIR="$work" TMP="$work" TEMP="$work"

signing=$(bash "$here/fetch-r18-vndk29-signing.sh" "$work")
key="$signing/com.android.vndk.v29"
apex="$work/com.android.vndk.v29.apex"
bash "$here/build-vndk29-apex.sh" "$1" "$2" "$3" "$4" \
    "$key.pem" "$key.x509.pem" "$key.pk8" "$apex"

unzip -p "$apex" apex_pubkey | cmp - "$key.pubkey"
openssl x509 -in "$key.x509.pem" -outform DER > "$work/expected-cert.der"
unzip -p "$apex" META-INF/CERT.RSA |
    openssl pkcs7 -inform DER -print_certs |
    openssl x509 -outform DER |
    cmp - "$work/expected-cert.der"

mv -n "$apex" "$output"
[[ ! -e $apex ]]
shasum -a 256 "$output"
