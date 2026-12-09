"""Write a newc ramdisk from TEST board data and native build outputs."""
import gzip
import json
from pathlib import Path
import stat
import struct
import sys

built, radio, output = map(Path, sys.argv[1:])
port = Path(__file__).resolve().parents[1]
board = port / 'board/ramdisk'
modules = {
    'k518-goodix.ko': built / 'modules/goodix.ko',
    'k518-audio/es8323.ko': built / 'modules/es8323.ko',
    'k518-audio/k518_analog.ko': built / 'modules/k518_analog.ko',
}
for mod in ('rtw_core', 'rtw_sdio', 'rtw_8723d', 'rtw_8723ds', 'rtw_8723x'):
    modules[f'k518-wifi/{mod}.ko'] = radio / f'{mod}.ko'
inputs = {
    **modules, 'init': built / 'init', 'k518-display.jar': built / 'display.jar',
    'k518-hwc.so': port / 'aosp/device/tcn/k518/graphics/hw/hwcomposer.rk30board.so',
}
archive = bytearray()
for entry in json.loads((board / 'layout.json').read_text()):
    name = entry['name']
    mode = int(entry['mode'], 8)
    payload = b''
    if stat.S_ISREG(mode):
        if name == 'ext4-pages':
            payload = gzip.decompress((board / 'files/ext4-pages.gz').read_bytes())
        else:
            payload = inputs.get(name, board / 'files' / name).read_bytes()
        if name == 'init' or name in modules:
            elf_type = 2 if name == 'init' else 1
            if payload[:6] != b'\x7fELF\x01\x01' or struct.unpack_from('<HH', payload, 16) != (elf_type, 40):
                sys.exit(f'{name} must be a little-endian 32-bit ARM ELF')
    path = name.encode('ascii') + b'\0'
    fields = [entry['ino'], mode, entry['uid'], entry['gid'], entry['links'], entry['mtime'],
              len(payload), *entry['dev'], *entry['rdev'], len(path), 0]
    archive.extend(b'070701' + ''.join(f'{v:08X}' for v in fields).encode('ascii') + path)
    archive.extend(bytes(-len(archive) % 4))
    archive.extend(payload)
    archive.extend(bytes(-len(archive) % 4))
with output.open('xb') as dest:
    dest.write(gzip.compress(archive, compresslevel=9, mtime=0))
