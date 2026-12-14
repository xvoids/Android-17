set -euo pipefail
python3 delta.py old new "$1" "$2"
python3 verify-package.py delta.zip delta.zip.sig "$1"
python3 simulate.py |grep "^PASS "
mkdir delivery
cp delta.zip delivery/update.zip
cp delta.zip.sig delivery/update.zip.sig
cd delivery
printf 'K518-TEST-17\nmng-ota-1\n2\n%s\n' "$(shasum -a256 update.zip |cut -d' ' -f1)" >manifest
openssl dgst -sha256 -sign "$2" -out manifest.sig manifest
openssl dgst -sha256 -verify <(openssl x509 -in "$1" -noout -pubkey) -signature manifest.sig manifest
shasum -a256 *
