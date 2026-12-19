"""Insert the K518 CID label in a private copy of the 202604 vendor filesystem."""
import hashlib
import os
from pathlib import Path
import re
import stat
import subprocess
import sys

CIL = '/etc/selinux/vendor_sepolicy.cil'
BASE = 'ba88c68cbe311beeb2b50ffb9830a96d3949c9ace6f24643029387b631231172'
LABEL = Path(__file__).with_name('test-inputs')/'k518-emmc-cid.cil'


def expected(data):
    if hashlib.sha256(data).hexdigest() != BASE:
        raise ValueError('Unrecognized vendor CIL')
    extra = LABEL.read_bytes()
    # Use relative source names in diagnostic comments to keep the exact
    # inode size, block layout, xattrs and all other filesystem bytes intact.
    prefix = b'system/sepolicy/'
    short = re.sub(rb'(?m)^(;;\* lmx [0-9]+ )system/sepolicy/(?=vendor/)', rb'\1', data,
                   count=(len(extra) + len(prefix) - 1) // len(prefix))
    result = short + extra
    if len(result) > len(data) or not short.endswith(b'\n'):
        raise ValueError('Insufficient diagnostic comment space')
    return result.ljust(len(data), b' ')


def install(image, debugfs):
    s = image.lstat()
    if not (stat.S_ISREG(s.st_mode) and s.st_nlink == 1 and s.st_uid == os.getuid()
            and s.st_size == 234881024 and image.name == 'padded'
            and image.parent.name.startswith('.vendor.')):
        raise ValueError('Expected a private padded TEST vendor candidate')

    def read(cmd):
        return subprocess.check_output([debugfs, '-R', cmd, image])

    if read('cat /etc/selinux/plat_sepolicy_vers.txt').strip() != b'202604':
        raise ValueError('Wrong vendor policy mapping')
    old = read('cat ' + CIL)
    new = expected(old)
    blocks = list(map(int, read('blocks ' + CIL).split()))
    if (len(blocks) != (len(old)+4095)//4096 or len(set(blocks)) != len(blocks)
            or not re.search(rb'(?m)^Block size: +4096$', read('stats'))):
        raise ValueError('Unexpected vendor extents')
    before = image.read_bytes()
    candidate = bytearray(before)
    for pos, block in enumerate(blocks):
        offset = block * 4096
        src = slice(pos*4096, (pos+1)*4096)
        dest = slice(offset, offset+len(old[src]))
        if before[dest] != old[src]:
            raise ValueError('Unexpected vendor block contents')
        candidate[dest] = new[src]
    with image.open('r+b') as stream:
        for pos, block in enumerate(blocks):
            stream.seek(block*4096)
            stream.write(new[pos*4096:(pos+1)*4096])
    if read('cat ' + CIL) != new or image.read_bytes() != candidate:
        raise ValueError('Vendor readback mismatch')
    print('Only vendor_sepolicy.cil changed. All other bytes identical.')
    print('vendor CIL', BASE, '->', hashlib.sha256(new).hexdigest())


if __name__ == '__main__':
    install(Path(sys.argv[1]), sys.argv[2])
