"""Write the timestamped, root-owned IKHEADERS archive on Darwin."""
from datetime import datetime
import os
from pathlib import Path
import sys
import tarfile

root, output = map(Path, sys.argv[1:])
# Kbuild formats this port's timestamp in MSK (UTC+3).
timestamp = int(datetime.strptime(os.environ["KBUILD_BUILD_TIMESTAMP"].replace(" MSK ", " +0300 "),
                                  "%a %b %d %H:%M:%S %z %Y").timestamp())

def normalize(info):
    info.uid = info.gid = 0
    info.uname = info.gname = ""
    info.mode = 0o755 if info.isdir() or info.mode & 0o111 else 0o644
    info.mtime = timestamp
    return info

if not (root / "include/linux/module.h").is_file():
    sys.exit("missing kernel headers")
with tarfile.open(output, "w:xz", format=tarfile.GNU_FORMAT) as tar:
    for path in [root, *sorted(root.rglob("*"), key=lambda p: os.fsencode(p.relative_to(root)))]:
        if path.name.startswith((".__afs", ".nfs")):
            continue
        name = "." if path == root else "./" + path.relative_to(root).as_posix()
        tar.add(path, arcname=name, recursive=False, filter=normalize)
