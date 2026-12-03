from pathlib import Path
import shutil
import sys
import tempfile

source, target = map(Path, sys.argv[1:])
source_dep, target_dep = [path.with_suffix(path.suffix + ".d") for path in (source, target)]
source_rule = str(source).encode() + b":"
target_rule = str(target).encode() + b":"
depfile = source_dep.read_bytes()
if not depfile.startswith(source_rule):
    raise ValueError(f"{source_dep} does not name its own target")
with tempfile.TemporaryDirectory(dir=target.parent, prefix=".reuse-") as work:
    temporary = Path(work)
    copied = temporary / "object"
    dependencies = temporary / "deps"
    shutil.copyfile(source, copied)
    shutil.copymode(source, copied)
    dependencies.write_bytes(target_rule + depfile[len(source_rule):])
    shutil.copymode(source_dep, dependencies)
    dependencies.replace(target_dep)
    copied.replace(target)
