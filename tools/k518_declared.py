"""Inventory-backed literal file references in Blueprint properties."""
from pathlib import Path
import gzip
import re


def select(work):
    tree = work/'run/platform17'
    paths = set()
    for bp in tree.rglob('*.bp'):
        relative = bp.relative_to(tree)
        if relative.parts[0]=='out' or '.git' in relative.parts or bp.resolve()!=bp or not bp.is_file():
            continue
        body = re.sub(r'//.*','',bp.read_text(errors='replace'))
        for name in re.findall(r'"([\w./+@-]+)"',body):
            path = relative.parent/name
            if '..' not in path.parts and not path.is_absolute():
                paths.add(str(path))
    found = {}
    with gzip.open(work/'reports/inventory.tsv.gz','rt') as stream:
        for line in stream:
            kind,size,name = line.rstrip('\n').split('\t')
            if kind=='symlink' or name not in paths:
                continue
            dest = tree/name
            if not dest.exists() and not dest.is_symlink():
                found[name] = int(size)
    return found
