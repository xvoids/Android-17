"""Rebuild the TEST newc archive, preserving metadata of its early boot devices."""
import gzip
import hashlib
from pathlib import Path
import struct
import sys

template, built, radio, output = map(Path, sys.argv[1:])
blob = template.read_bytes()
if hashlib.sha256(blob).hexdigest() != '8a592b395bc7eb1386b6324bff8e8d50749be403d92991388b52301e3a3e8734':
    sys.exit('unexpected TEST ramdisk template')
source = gzip.decompress(blob)
replacements = {
    'init': built / 'init',
    'k518-goodix.ko': built / 'modules/goodix.ko',
    'k518-audio/es8323.ko': built / 'modules/es8323.ko',
    'k518-audio/k518_analog.ko': built / 'modules/k518_analog.ko',
}
for mod in ('rtw_core', 'rtw_sdio', 'rtw_8723d', 'rtw_8723ds', 'rtw_8723x'):
    replacements[f'k518-wifi/{mod}.ko'] = radio / f'{mod}.ko'

archive = bytearray()
offset = 0
while offset < len(source):
    if source[offset:offset+6] != b'070701':
        sys.exit('invalid newc header')
    header = bytearray(source[offset:offset+110])
    size = int(header[54:62], 16)
    namesize = int(header[94:102], 16)
    start = (offset + 110 + namesize + 3) & ~3
    name = source[offset+110:offset+110+namesize-1].decode('ascii')
    payload = source[start:start+size]
    if name in replacements:
        payload = replacements.pop(name).read_bytes()
        elf_type = 2 if name == 'init' else 1
        if payload[:6] != b'\x7fELF\x01\x01' or struct.unpack_from('<HH', payload, 16) != (elf_type, 40):
            sys.exit(f'{name} must be a little-endian 32-bit ARM ELF')
        header[54:62] = f'{len(payload):08X}'.encode('ascii')
    archive.extend(header)
    archive.extend(source[offset+110:start])
    archive.extend(payload)
    archive.extend(bytes(-len(archive) % 4))
    offset = (start + size + 3) & ~3
if replacements or name != 'TRAILER!!!':
    sys.exit('incomplete TEST ramdisk')
with output.open('xb') as dest:
    dest.write(gzip.compress(archive, compresslevel=9, mtime=0))
