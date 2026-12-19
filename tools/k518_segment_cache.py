"""Pass verified, immutable UDIF parts between compact build stages in RAM."""
import fcntl
import hashlib
import json
import os
from pathlib import Path
import shutil
import sys
import time

# Debian x86_64 linux/fcntl.h. Some CPython builds omit the seal constants.
ADD = getattr(fcntl, 'F_ADD_SEALS', 1033)
GET = getattr(fcntl, 'F_GET_SEALS', 1034)
SEALS = 0x0F  # seal, shrink, grow, write
KEY = 'K518_SEGMENT_FDS'
EARLY = 24


def descriptors():
    fds = tuple(map(int, os.environ[KEY].split()))
    if len(fds) != 40:
        raise ValueError('Expected 40 private segment descriptors')
    for index, fd in enumerate(fds, 1):
        if fd < 64 or os.readlink(f'/proc/self/fd/{fd}') != f'/memfd:k518-{index} (deleted)':
            raise ValueError('Unexpected segment descriptor')
    return fds


def allocate():
    fds = []
    for index in range(1, 41):
        tmp = os.memfd_create(f'k518-{index}', os.MFD_ALLOW_SEALING)
        fd = fcntl.fcntl(tmp, fcntl.F_DUPFD, 64)
        os.close(tmp)
        os.set_inheritable(fd, True)
        fds.append(fd)
    os.environ[KEY] = ' '.join(map(str, fds))
    return descriptors()


def transfer(path, fd, sha, original):
    from k518_dmg import stamp
    if stamp(path) != original or path.stat().st_nlink != 1 or os.fstat(fd).st_size:
        raise ValueError('Changed input or nonempty cache slot: '+path.name)
    with path.open('rb') as src, os.fdopen(os.dup(fd), 'wb') as dest:
        shutil.copyfileobj(src, dest, length=1 << 20)
    fcntl.fcntl(fd, ADD, SEALS)
    cached = Path(f'/proc/self/fd/{fd}')
    with cached.open('rb') as src:
        if hashlib.file_digest(src, 'sha256').hexdigest() != sha:
            raise ValueError('Cached segment failed SHA-256: '+path.name)
    if stamp(path) != original or path.stat().st_nlink != 1:
        raise ValueError('Segment changed during transfer: '+path.name)
    path.unlink()


def complete(root):
    """Move the last 16 parts after Q. Every access opens a fresh read offset."""
    from k518_dmg import PIN, segment_name
    started = time.monotonic_ns()
    manifest = (root/'platform.sha256').read_bytes()
    if hashlib.sha256(manifest).hexdigest() != PIN:
        raise ValueError('Unexpected source manifest')
    pins = {name:sha for sha,name in map(str.split, manifest.decode().splitlines())}
    receipts = json.loads((root/'reports/verified-kit.json').read_text())
    fds = descriptors()
    files = {}
    moved = 0
    for i, fd in enumerate(fds, 1):
        item = root/'parts'/segment_name(i)
        sha, original = receipts[item.name]
        if sha != pins[item.name]:
            raise ValueError('Changed manifest receipt')
        if not os.fstat(fd).st_size:
            if i <= EARLY:
                raise ValueError('Missing early segment')
            transfer(item, fd, sha, original)
            moved += original[2]
        if (fcntl.fcntl(fd, GET) != SEALS or os.fstat(fd).st_size != original[2]
                or os.path.lexists(item)):
            raise ValueError('Unsealed or duplicate cache entry')
        files[i] = Path(f'/proc/self/fd/{fd}')
    print('Verified RAM cache', len(files), 'moved_bytes', moved, 'duration_ms',
          (time.monotonic_ns()-started)//10**6, flush=True)
    return files


if __name__ == '__main__':
    allocate()
    script = Path(__file__).resolve().parents[1]/'build-test-linux.sh'
    os.execv(script, [str(script), *sys.argv[1:]])
