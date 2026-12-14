"""K518 system-only chunks. Host reference receiver accepts regular files only."""
import hashlib
import os
import stat
import subprocess
from pathlib import Path

CHUNK = 8 * 1024 * 1024
COUNT = 116
SIZE = COUNT * CHUNK
MAGIC = b"K518-system-v1\n"


def manifest(image):
    if image.stat().st_size != SIZE or not image.is_file():
        raise ValueError("Expected 928 MiB system.img")
    full = hashlib.sha256()
    hashes = []
    with image.open('rb') as source:
        for index in range(COUNT):
            data = source.read(CHUNK)
            if len(data) != CHUNK:
                raise ValueError(f"Short image at chunk {index}")
            full.update(data)
            hashes.append(hashlib.sha256(data).digest())
    return MAGIC + full.digest() + b''.join(hashes)


def verify(header, signature, public_key):
    if len(header) != len(MAGIC) + 32 * (COUNT + 1) or not header.startswith(MAGIC):
        raise ValueError("Wrong target or manifest size")
    subprocess.run(['openssl', 'dgst', '-sha256', '-verify', public_key,
                    '-signature', signature], input=header, check=True)
    return header[len(MAGIC):]


def receive(destination, header, signature, public_key, fetch):
    """Retry with the same trusted key and header. Recheck all completed chunks."""
    hashes = verify(header, signature, public_key)
    if not stat.S_ISREG(destination.lstat().st_mode):
        raise ValueError("Host replay requires a regular file")
    fd = os.open(destination, os.O_RDWR | os.O_NOFOLLOW)
    with os.fdopen(fd, 'r+b', buffering=0) as target:
        info = os.fstat(fd)
        if not stat.S_ISREG(info.st_mode) or info.st_size < SIZE or info.st_nlink != 1:
            raise ValueError("Invalid replay destination")
        written = 0
        for index in range(COUNT):
            offset = index * CHUNK
            digest = hashes[32*(index+1):32*(index+2)]
            if hashlib.sha256(os.pread(fd, CHUNK, offset)).digest() == digest:
                continue
            data = fetch(index)
            if len(data) != CHUNK or hashlib.sha256(data).digest() != digest:
                raise ValueError(f"Bad chunk {index}")
            if os.pwrite(fd, data, offset) != CHUNK:
                raise IOError(f"Short write at {index}")
            os.fsync(fd)
            if hashlib.sha256(os.pread(fd, CHUNK, offset)).digest() != digest:
                raise IOError(f"Readback failed at {index}")
            written += 1
        target.seek(0)
        full = hashlib.sha256()
        for _ in range(COUNT):
            full.update(target.read(CHUNK))
        if full.digest() != hashes[:32]:
            raise IOError("System readback mismatch")
        return written
