"""Measure and replay a K518 in-place system delta on host files only."""
import argparse
from collections import Counter, deque
import hashlib
import mmap
from pathlib import Path
import struct
import zlib

BLOCK = 4096
SIZE = 928 * 1024 * 1024
LITERAL = 0xffffffff


def block(image, index):
    start = index * BLOCK
    return image[start:start + BLOCK]


def plan(source, target):
    positions = {}
    writes = {}
    for i in range(SIZE // BLOCK):
        data = block(source, i)
        if data != block(target, i):
            writes[i] = LITERAL
            positions.setdefault(hashlib.sha256(data).digest(), i)
        else:
            positions[hashlib.sha256(data).digest()] = i
    for i in writes:
        data = block(target, i)
        candidate = positions.get(hashlib.sha256(data).digest())
        if candidate is not None and block(source, candidate) == data:
            writes[i] = candidate

    readers = Counter(writes.values())
    ready = deque(i for i in writes if not readers[i])
    remaining = iter(list(writes))
    while writes:
        if not ready:
            # Break a cycle by storing one target block in the package.
            i = next(i for i in remaining if i in writes)
            dependency = writes[i]
            writes[i] = LITERAL
            readers[dependency] -= 1
            ready.append(dependency)
        i = ready.popleft()
        dependency = writes.pop(i)
        if dependency != LITERAL:
            readers[dependency] -= 1
            if not readers[dependency] and dependency in writes:
                ready.append(dependency)
        yield i, dependency


def measure(source, target):
    compressor = zlib.compressobj(6)
    count = copies = size = 0
    print('source', hashlib.sha256(source).hexdigest(), flush=True)
    expected = hashlib.sha256(target).hexdigest()
    for dest, src in plan(source, target):
        record = struct.pack('<II', dest, src)
        if src == LITERAL:
            data = block(target, dest)
            record += data
        else:
            data = block(source, src)
            copies += 1
        source[dest * BLOCK:(dest + 1) * BLOCK] = data
        size += len(compressor.compress(record))
        count += 1
    size += len(compressor.flush())
    if hashlib.sha256(source).hexdigest() != expected:
        raise ValueError('Replay mismatch')
    print('target', expected, 'writes', count, 'copies', copies, 'compressed bytes', size)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('target', type=Path)
    args = parser.parse_args()
    for path in (args.source, args.target):
        if not path.is_file() or path.stat().st_size != SIZE:
            parser.error('Expected regular 928 MiB system images')
    with args.source.open('rb') as old, args.target.open('rb') as new:
        with mmap.mmap(old.fileno(), SIZE, access=mmap.ACCESS_COPY) as source:
            with mmap.mmap(new.fileno(), SIZE, access=mmap.ACCESS_READ) as target:
                measure(source, target)
