from pathlib import Path
import base64,subprocess,sys
from make_recovery_install import signed_zip
script="""#!/sbin/sh
set -eu
result=/cache/recovery/k518-check
echo BRIDGE > "$result"
"""+Path('read-inbox').read_text()+"""
export TMPDIR=/tmp
echo VERIFY > "$result"
$b base64 -d > verifier <<'B64'
"""+base64.encodebytes(Path('verifier').read_bytes()).decode()+"""B64
$b chmod 700 verifier
./verifier
echo SIGNED > "$result"
$b unzip -p pending.zip META-INF/com/google/android/update-binary > install
[ -s install ]
exec /sbin/sh install "$1" "$2" "$PWD/pending.zip"
"""
cert,key=sys.argv[1:]
Path('bridge.sh').write_text(script)
Path('bridge.zip').write_bytes(signed_zip(script,cert,key))
subprocess.run(['openssl','dgst','-sha256','-sign',key,'-out','bridge.zip.sig','bridge.zip'],check=True)
