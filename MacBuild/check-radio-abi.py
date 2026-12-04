"""Check ARM32 module symbol versions against this kernel and K518 Linux reference."""
import csv
from pathlib import Path
import struct
import subprocess
import sys
import tempfile

root = Path(sys.argv[1])
reference = Path(__file__).parent / "verification/linux-radio-module-crcs.tsv"
with reference.open() as stream:
    expected = {(row["module"], row["symbol"]): int(row["crc32"], 16)
                for row in csv.DictReader(stream, delimiter="\t")}
exports = {}
for path in (root / "out/Module.symvers", root / "radio-src/Module.symvers"):
    for line in path.read_text().splitlines():
        crc, name, *_ = line.split()
        exports[name] = int(crc, 16)

with tempfile.TemporaryDirectory(dir=root / "tmp") as work:
    for module in sorted({mod for mod, _ in expected}):
        ko = root / "radio" / (module + ".ko")
        versions = Path(work) / "versions"
        subprocess.run(["arm-none-eabi-objcopy", "--dump-section", f"__versions={versions}",
                        str(ko), str(Path(work) / "copy.ko")], check=True)
        imported = {}
        for crc, namebuf in struct.iter_unpack("<I60s", versions.read_bytes()):
            name = namebuf.split(b"\0", 1)[0].decode("ascii")
            if name in imported or expected.get((module, name)) != crc or exports.get(name) != crc:
                sys.exit(f"unexpected symbol version in {module}: {name} (0x{crc:08x})")
            imported[name] = crc
        if "module_layout" not in imported:
            sys.exit(f"missing module_layout in {module}")
        print(f"{module}: {len(imported)} verified symbol versions")
