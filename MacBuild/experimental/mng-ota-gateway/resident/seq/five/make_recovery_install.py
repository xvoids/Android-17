import io, struct, subprocess, zipfile
def signed_zip(script, cert, key):
    buf = io.BytesIO()
    with zipfile.ZipFile(buf, 'w') as archive:
        archive.writestr('META-INF/com/google/android/update-binary', script)
    content = buf.getvalue()[:-2]
    signature = subprocess.check_output([
        'openssl', 'cms', '-sign', '-binary', '-noattr', '-md', 'sha256',
        '-signer', cert, '-inkey', key, '-outform', 'DER'], input=content)
    length = struct.pack('<H', len(signature) + 6)
    trailer = length + signature + length + b'\xff\xff' + length
    if b'PK\x05\x06' in trailer:
        raise ValueError('Ambiguous ZIP footer')
    return content + trailer
