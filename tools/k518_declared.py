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


def resources(work):
    """Cover explicit resource directories, including trees populated only in part."""
    tree = work/'run/platform17'
    dirs = set()
    for bp in tree.rglob('Android.bp'):
        relative = bp.relative_to(tree)
        if relative.parts[0]=='out' or '.git' in relative.parts or bp.resolve()!=bp or not bp.is_file():
            continue
        body = re.sub(r'//.*','',bp.read_text(errors='replace'))
        for group in re.findall(r'^\s*(?:resource_dirs|java_resource_dirs|asset_dirs)\s*:\s*\[([^\]]+)\]',body,re.M):
            for name in re.findall(r'"([\w./+@-]+)"',group):
                path = relative.parent/name
                if '..' in path.parts or path.is_absolute() or name=='.':
                    continue
                dirs.add(str(path))
    dirs.update(NPU_DIRS)
    found = {}
    with gzip.open(work/'reports/inventory.tsv.gz','rt') as stream:
        for line in stream:
            kind,size,name = line.rstrip('\n').split('\t')
            if kind=='symlink':
                continue
            parent = name.rpartition('/')[0]
            while parent and parent not in dirs:
                parent = parent.rpartition('/')[0]
            if not parent and not (name.startswith('packages/services/display_safety/') and name.endswith('_contexts')):
                continue
            dest = tree/name
            if not dest.exists() and not dest.is_symlink():
                found[name] = int(size)
    return found


NPU_DIRS = tuple('packages/modules/NpuManager/tests/cts/DelegateApp/'+name for name in ('assets','res'))


def npu_inputs(work):
    found = {}
    with gzip.open(work/'reports/inventory.tsv.gz','rt') as stream:
        for line in stream:
            kind,size,name = line.rstrip('\n').split('\t')
            if kind!='symlink' and name.startswith(tuple(d+'/' for d in NPU_DIRS)):
                found[name] = int(size)
    if len(found)!=43 or sum(found.values())!=2193188952:
        raise ValueError('Unexpected NPU test inventory')
    return found
