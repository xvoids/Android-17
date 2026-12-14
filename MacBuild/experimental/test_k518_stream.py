"""Run with OLD_SYSTEM NEW_SYSTEM. Uses a disposable signing key and disk copy."""
from pathlib import Path
import os
import shutil
import subprocess
import sys
import tempfile
from k518_stream import CHUNK, SIZE, manifest, receive


def check(old, new, tmp):
    header = manifest(new)
    key, public, sig = (tmp / name for name in ('private', 'public', 'signature'))
    subprocess.run(['openssl', 'genrsa', '-out', key, '2048'], check=True)
    subprocess.run(['openssl', 'rsa', '-in', key, '-pubout', '-out', public], check=True)
    subprocess.run(['openssl', 'dgst', '-sha256', '-sign', key, '-out', sig],
                   input=header, check=True)
    key.unlink()
    disk = tmp / 'disk'
    if old.stat().st_size != SIZE:
        raise ValueError("Unexpected baseline")
    shutil.copyfile(old, disk)
    guard = os.urandom(65536)
    with disk.open('ab') as out:
        out.write(guard)
    with new.open('rb') as source:
        def fetch(i):
            return os.pread(source.fileno(), CHUNK, i * CHUNK)

        try:
            receive(disk, header[:-1] + bytes([header[-1] ^ 1]), sig, public, fetch)
        except subprocess.CalledProcessError:
            print('Rejected changed manifest')
        else:
            raise AssertionError('Accepted tampered manifest')

        sent = []
        def interrupt(i):
            if len(sent) == 7:
                return fetch(i)[:-1]
            sent.append(i)
            return fetch(i)

        try:
            receive(disk, header, sig, public, interrupt)
        except ValueError as exc:
            assert str(exc).startswith('Bad chunk')
        else:
            raise AssertionError('Accepted truncated chunk')
        assert len(sent) == 7
        with disk.open('r+b') as out:
            out.seek(sent[-1] * CHUNK)
            out.write(bytes([fetch(sent[-1])[0] ^ 1]))
        resumed = []
        def retry(i):
            resumed.append(i)
            return fetch(i)

        print('Rewritten on resume', receive(disk, header, sig, public, retry))
        assert resumed[0] == sent[-1] and not set(sent[:-1]).intersection(resumed)
        assert receive(disk, header, sig, public, lambda i: sys.exit(1)) == 0
    with disk.open('rb') as result:
        result.seek(SIZE)
        assert result.read() == guard
    print('PASS: replay, torn chunk repair, idempotency, protected tail')


if __name__ == '__main__':
    with tempfile.TemporaryDirectory(dir='.') as folder:
        check(Path(sys.argv[1]), Path(sys.argv[2]), Path(folder))
