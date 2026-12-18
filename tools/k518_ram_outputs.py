"""Reuse the parsed Ninja shards' RAM for temporary Rust and ABI files."""
from contextlib import contextmanager
import hashlib
import json
import os
from pathlib import Path
import re
import signal
import stat
import subprocess
import tempfile
import time

ACTIVE = Path('out/.k518-scratch')
SHM = Path('/dev/shm')
GIB = 1 << 30
NAME = re.compile(r'out/soong/\.intermediates/[A-Za-z0-9_@./+~=-]+\.(?:rlib|sdump|lsdump)')


def require(ok):
    if not ok:
        raise ValueError('Unexpected TEST scratch identity')


def identity(info):
    return info.st_dev, info.st_ino, info.st_size, info.st_mtime_ns, info.st_ctime_ns, info.st_nlink


def safe(path):
    return (NAME.fullmatch(str(path)) and '..' not in path.parts and
            path.parent.resolve() == path.parent.absolute())


def destination(folder, path):
    return folder/hashlib.sha256(os.fsencode(path)).hexdigest()/path.name


@contextmanager
def publishing():
    # Delay the budget runner's termination request until its cleanup
    # process can account for all temporary data through the ledger.
    mask = signal.pthread_sigmask(signal.SIG_BLOCK, {signal.SIGTERM, signal.SIGINT, signal.SIGHUP})
    try:
        yield
    finally:
        signal.pthread_sigmask(signal.SIG_SETMASK, mask)


def discard(path, target, saved):
    # A process killed during a copy may have left the regular output in place.
    if os.path.lexists(target):
        require(target.resolve() == target and target.is_file() and identity(target.lstat()) == saved)
    link = path.with_name('.k518-'+target.parent.name)
    if link.is_symlink():
        require(safe(path) and os.readlink(link) == str(target))
        link.unlink()
    if path.is_symlink():
        require(safe(path) and os.readlink(path) == str(target))
        path.unlink()
    if os.path.lexists(target):
        target.unlink()
    if target.parent.exists():
        target.parent.rmdir()


def close():
    if not os.path.lexists(ACTIVE):
        return
    require(ACTIVE.resolve() == ACTIVE.absolute() and ACTIVE.is_file() and ACTIVE.stat().st_nlink == 1)
    with ACTIVE.open() as log:
        name, dev, ino = json.loads(next(log))
        require(re.fullmatch('k518-data-[a-z0-9_]{8}', name))
        folder = SHM/name
        if os.path.lexists(folder):
            require(folder.resolve() == folder and folder.is_dir() and
                    identity(folder.stat())[:2] == (dev, ino) and folder.stat().st_uid == os.getuid())
        for line in log:
            name, saved = json.loads(line)
            path = Path(name)
            require(NAME.fullmatch(name) and '..' not in path.parts)
            discard(path, destination(folder, path), tuple(saved))
    if folder.exists():
        folder.rmdir()
    ACTIVE.unlink()


def room(size):
    group = Path('/sys/fs/cgroup')
    if not (group/'memory.max').is_file():
        return False
    limit = (group/'memory.max').read_text().strip()
    if not limit.isdigit():
        return False
    # Use only reclaimable file cache as headroom. Leave room for four workers.
    counts = dict(row.split() for row in (group/'memory.stat').read_text().splitlines())
    available = int(limit)-int((group/'memory.current').read_text())+int(counts['inactive_file'])
    fs = os.statvfs(SHM)
    return available >= size+8*GIB and fs.f_bavail*fs.f_frsize >= size+GIB


class Scratch:
    def __init__(self):
        self.log = None
        self.held = {}
        self.total = self.live = self.peak = self.count = 0

    def start(self):
        # EdgeStarted follows Ninja's complete manifest load and graph scan.
        # Keep the original compressed copies for an interrupted build.
        if not Path('../../reports/shard-store.active').is_file():
            return
        subprocess.run(['/usr/bin/python3', '-I', '../../shard-store.py', 'close'], check=True)
        require(not os.path.lexists(ACTIVE))
        with publishing():
            self.folder = Path(tempfile.mkdtemp(prefix='k518-data-', dir=SHM))
            self.log = ACTIVE.open('x')
            print(json.dumps([self.folder.name, *identity(self.folder.stat())[:2]]), file=self.log, flush=True)

    def put(self, name, info):
        if not self.log or not name.endswith((b'.rlib', b'.sdump', b'.lsdump')):
            return
        blocks = info.st_blocks*512
        if (blocks < 128*1024 or self.live + blocks > 6*GIB or info.st_size > blocks
                or info.st_nlink != 1 or not room(blocks)):
            return
        path = Path(os.fsdecode(name))
        require(safe(path) and name not in self.held)
        target = destination(self.folder, path)
        # Write a temporary file under an owned directory. The ledger is
        # flushed before publishing either name on the build filesystem.
        with publishing(), tempfile.TemporaryDirectory(dir=self.folder, prefix='.copy-') as tmp:
            copy = Path(tmp)/path.name
            checksum = hashlib.sha256()
            with path.open('rb') as src, copy.open('xb') as dst:
                require(identity(os.fstat(src.fileno())) == identity(info))
                while chunk := src.read(1 << 20):
                    checksum.update(chunk)
                    dst.write(chunk)
            os.chmod(copy, stat.S_IMODE(info.st_mode))
            os.utime(copy, ns=(info.st_atime_ns, info.st_mtime_ns))
            with copy.open('rb') as src:
                require(hashlib.file_digest(src, 'sha256').digest() == checksum.digest())
            require(identity(copy.stat())[2:4] == identity(info)[2:4] and identity(path.lstat()) == identity(info))
            target.parent.mkdir()
            copy.rename(target)
            saved = identity(target.stat())
            print(json.dumps([str(path), saved]), file=self.log, flush=True)
        # An already-running reader keeps its original fd. All later readers
        # see the checked copy under the same name, size and modification time.
        link = path.with_name('.k518-'+target.parent.name)
        link.symlink_to(target)
        try:
            require(identity(path.lstat()) == identity(info))
            link.replace(path)
        finally:
            if link.is_symlink() and os.readlink(link) == str(target):
                link.unlink()
        self.held[name] = (path, target, saved, blocks)
        self.count += 1
        self.live += blocks
        self.total += blocks
        self.peak = max(self.live, self.peak)
        if self.count % 100 == 0:
            self.record()

    def retire(self, name):
        if name not in self.held:
            return False
        path, target, saved, blocks = self.held.pop(name)
        require(path.is_symlink() and identity(target.stat()) == saved)
        discard(path, target, saved)
        self.live -= blocks
        return True

    def record(self):
        with Path('../../reports/ram-outputs.tsv').open('a') as log:
            print(time.time_ns()//1000000, self.count, self.total, self.live, self.peak, sep='\t', file=log)

    def finish(self):
        if self.log:
            self.log.close()
            self.record()
            close()


if __name__ == '__main__':
    require(Path.cwd().parts[-2:] == ('run', 'platform17'))
    close()
