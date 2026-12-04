"""Pack a freshly built ARM zImage with the K518 TEST ramdisk and board resource."""
import argparse
import hashlib
from pathlib import Path
import struct

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("kernel", type=Path)
parser.add_argument("second", type=Path)
parser.add_argument("output", type=Path)
parser.add_argument("--ramdisk", type=Path, help="ramdisk emitted by build-test-ramdisk")
args = parser.parse_args()
port = Path(__file__).resolve().parents[1]
header = bytearray((port / "boot/header.bin").read_bytes())
page, = struct.unpack_from("<I", header, 36)
if header[:8] != b"ANDROID!" or len(header) != page or page != 16384:
    parser.error("unexpected K518 boot header")
kernel = args.kernel.read_bytes()
if kernel[36:40] != bytes.fromhex("18286f01"):
    parser.error("expected a compiled ARM zImage")
ramdisk = (args.ramdisk or port / "boot/ramdisk.gz").read_bytes()
second = args.second.read_bytes()
for name, data, digest in (
    ("ramdisk", ramdisk, "8a592b395bc7eb1386b6324bff8e8d50749be403d92991388b52301e3a3e8734"),
    ("second", second, "8208d90639ee712eef704664f03748636d9a112d23986b8a64fe31d037167b7d"),
):
    if name == "ramdisk" and args.ramdisk is not None:
        if data[:3] != bytes.fromhex("1f8b08"):
            parser.error("expected a gzip-compressed TEST ramdisk")
        continue
    if hashlib.sha256(data).hexdigest() != digest:
        parser.error(f"{name} differs from TEST build 17")
parts = (kernel, ramdisk, second)
boot_id = hashlib.sha1()
for field, part in zip((8, 16, 24), parts):
    size = struct.pack("<I", len(part))
    header[field:field + 4] = size
    boot_id.update(part)
    boot_id.update(size)
boot_id.update(header[32:576])
header[576:596] = boot_id.digest()
payload = header + b"".join(part + bytes(-len(part) % page) for part in parts)
capacity = 32 << 20
if len(payload) > capacity:
    parser.error("boot partition capacity exceeded")
with args.output.open("xb") as output:
    output.write(payload)
    output.truncate(capacity)
