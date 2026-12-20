"""Read the pinned multipart TEST UDIF APFS partition without mounting."""
from bisect import bisect_right
from functools import lru_cache
import io
import json
import hashlib
import lzma
import plistlib
import struct


PIN = '5cb1bf087aeddd0877027c525437cb231aa9bc2557e4ccd7b6d31c9b2d5b7843'


def segment_name(n):
    if not 1 <= n <= 40:
        raise ValueError('Segment number out of range')
    return 'platform.dmg' if n == 1 else f'platform.{n:03d}.dmgpart'


def stamp(path):
    if path.is_symlink() or not path.is_file():
        raise ValueError(f'Expected regular segment {path}')
    metadata = path.stat()
    return [metadata.st_dev, metadata.st_ino, metadata.st_size,
            metadata.st_mtime_ns, metadata.st_ctime_ns]


def check_receipt(parts):
    manifest = (parts.parent/'platform.sha256').read_bytes()
    if hashlib.sha256(manifest).hexdigest() != PIN:
        raise ValueError('Unexpected kit manifest')
    receipt = json.loads((parts.parent/'reports/verified-kit.json').read_text())
    for row in manifest.decode().splitlines():
        digest, name = row.split()
        if receipt.get(name) != [digest, stamp(parts/name)]:
            raise ValueError('Changed segment: rerun kit before reading ' + name)


class Partition(io.RawIOBase):
    def __init__(self, path):
        check_receipt(path)
        self.load_table(path)

    def load_table(self, path):
        self.path = path
        self.pos = 0
        with self.segment(1).open('rb') as f:
            f.seek(-512, 2)
            footer = f.read()
            if footer[:4] != b'koly' or struct.unpack_from('>II', footer, 56) != (1, 40):
                raise ValueError('Unexpected UDIF segment')
            offset, length = struct.unpack_from('>QQ', footer, 216)
            f.seek(offset)
            table = plistlib.loads(f.read(length))['resource-fork']['blkx']
        raw, = [r['Data'] for r in table if 'Apple_APFS' in r['Name']]
        self.size = struct.unpack_from('>Q', raw, 16)[0] * 512
        self.starts = []
        self.runs = []
        end = 0
        for kind, _, start, sectors, off, count in struct.iter_unpack('>IIQQQQ', raw[204:]):
            if kind == 0xffffffff:
                break
            if kind not in (2, 0x80000008) or start*512 != end or not sectors:
                raise ValueError('Unsupported or discontinuous UDIF')
            self.starts.append(end)
            self.runs.append((kind, sectors*512, off, count))
            end += sectors*512
        if end != self.size:
            raise ValueError('Incomplete APFS extent map')

    def segment(self, n):
        return self.path / segment_name(n)

    @lru_cache(maxsize=256)
    def block(self, i):
        _, length, offset, count = self.runs[i]
        buf = bytearray()
        while len(buf) < count:
            index, pos = divmod(offset+len(buf), 1 << 29)
            with self.segment(index+1).open('rb') as f:
                f.seek(pos)
                chunk = f.read(min(count-len(buf), (1 << 29)-pos))
            if not chunk:
                raise EOFError('Short UDIF data')
            buf.extend(chunk)
        plain = lzma.decompress(buf)
        if len(plain) != length:
            raise ValueError('Bad APFS block length')
        return plain

    def seekable(self):
        return True

    def readable(self):
        return True

    def tell(self):
        return self.pos

    def seek(self, offset, whence=0):
        pos = (0, self.pos, self.size)[whence] + offset
        if pos < 0:
            raise ValueError('Negative seek')
        self.pos = pos
        return pos

    def read(self, size=-1):
        stop = self.size if size < 0 else min(self.size, self.pos+size)
        output = bytearray()
        while self.pos < stop:
            i = bisect_right(self.starts, self.pos)-1
            rel = self.pos-self.starts[i]
            kind, length, _, _ = self.runs[i]
            n = min(stop-self.pos, length-rel)
            output.extend(bytes(n) if kind == 2 else self.block(i)[rel:rel+n])
            self.pos += n
        return bytes(output)


def exact_child(folder, name):
    """Some libfsapfs short-name lookups return the parent directory."""
    from unicodedata import normalize
    if folder is None:
        return None
    entry = folder.get_sub_file_entry_by_name(name)
    if entry and entry.name == name:
        return entry
    matches = [e for e in folder.sub_file_entries
               if normalize('NFC', e.name) == normalize('NFC', name)]
    if len(matches) > 1:
        raise ValueError('Ambiguous APFS name: '+name)
    return matches[0] if matches else None
