"""Pack the fixed K518 page layout. Partition padding starts clean."""
import struct
import sys
from pathlib import Path

root = Path(__file__).resolve().parents[1]
header = (root / 'boot/header.bin').read_bytes()
page, = struct.unpack_from('<I', header, 36)
image = bytearray(header)
assert header[:8] == b'ANDROID!' and len(image) == page == 16384
for offset, path in [(8, Path(sys.argv[1])), (16, root/'boot/ramdisk.gz'), (24, root/'boot/second.bin')]:
    content = path.read_bytes()
    size, = struct.unpack_from('<I', header, offset)
    if len(content) != size:
        raise ValueError(f'Unexpected component size: {path}')
    image.extend(content)
    image.extend(bytes(-len(content) % page))
if len(image) > 32 << 20:
    raise ValueError('boot partition overflow')
Path(sys.argv[2]).write_bytes(image.ljust(32 << 20, b'\0'))
