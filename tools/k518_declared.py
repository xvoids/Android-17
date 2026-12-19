"""Inventory-backed literal file references in Blueprint properties."""
from pathlib import Path
import gzip
import json
import re
import tempfile

from k518_definitions import digest


def java_input(name):
    # Java and Kotlin source groups often use recursive globs with no
    # individual source labels. Preserve overlays and exclude tool snapshots.
    return (name.endswith(('.java','.kt','.aidl','.proto'))
            and not name.startswith(('prebuilts/','out/','.git/','cts/','platform_testing/'))
            and not any(p in ('', '.', '..', '.git') for p in name.split('/')))


def select(work):
    tree = work/'run/platform17'
    paths = set()
    native = {}
    # Literal-only extraction loses whole translation units when Blueprint
    # expands a wildcard over an empty/partial directory (for example ICU).
    pattern = re.compile(r'"([\w./+@-]*\*[\w./+@*-]*\.(?:cpp|cc|c|S|s|asm))"')
    for bp in tree.rglob('*.bp'):
        relative = bp.relative_to(tree)
        if relative.parts[0]=='out' or '.git' in relative.parts or bp.resolve()!=bp or not bp.is_file():
            continue
        body = re.sub(r'//.*','',bp.read_text(errors='replace'))
        for name in re.findall(r'"([\w./+@-]+)"',body):
            path = relative.parent/name
            if '..' not in path.parts and not path.is_absolute():
                paths.add(str(path))
        for group in re.findall(r'^\s*srcs\s*:\s*\[([^\]]+)\]', body, re.M):
            for name in pattern.findall(group):
                full = relative.parent/name
                if full.is_absolute() or '..' in full.parts or '.git' in full.parts:
                    continue
                prefix = str(full).split('*',1)[0].rpartition('/')[0]
                expr = re.escape(str(full)).replace(r'\*\*/','(?:.*/)?').replace(r'\*','[^/]*')
                native.setdefault(prefix,set()).add(re.compile(expr))

    def matched(name):
        # Rust Blueprint entries often name only the crate root. Keep the
        # sibling and nested modules of declared crates from the same kit.
        if name.endswith('.rs'):
            folder = name.rpartition('/')[0]
            while folder:
                if folder+'/lib.rs' in paths or folder+'/main.rs' in paths:
                    return True
                folder = folder.rpartition('/')[0]
            return False
        if not name.endswith(('.cpp','.cc','.c','.S','.s','.asm')):
            return False
        parent = name.rpartition('/')[0]
        while True:
            if any(rx.fullmatch(name) for rx in native.get(parent,())):
                return True
            if not parent:
                return False
            parent = parent.rpartition('/')[0]

    found = {}
    with gzip.open(work/'reports/inventory.tsv.gz','rt') as stream:
        for line in stream:
            kind,size,name = line.rstrip('\n').split('\t')
            if kind=='symlink' or (name not in paths and not matched(name) and not java_input(name)):
                continue
            dest = tree/name
            if not dest.exists() and not dest.is_symlink() and dest.resolve()==dest:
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


def _publish(path, text):
    with tempfile.NamedTemporaryFile('w', dir=path.parent, encoding='utf-8', delete=False) as f:
        f.write(text)
    Path(f.name).replace(path)


def _checked_rows(rows):
    result = {}
    for name, size in rows:
        if (not isinstance(name, str) or name in result or type(size) is not int or size < 0
                or any(part in ('', '.', '..', '.git') for part in name.split('/'))
                or any(ch in name for ch in '\\\t\r\n\0')):
            raise ValueError('Unsafe or duplicate selection entry')
        result[name] = size
    return result


def staged_selection(work, group):
    """Freeze missing paths before extraction, including across a partial Wear import."""
    if group not in ('declared', 'resource', 'npu'):
        raise ValueError('Unknown input group')
    reports = work/'reports'
    listing = reports/f'{group}-selection.tsv'
    receipt = reports/f'{group}-selection.sha256'
    index = reports/f'{group}-extents.jsonl'
    journal = reports/f'{group}-inputs.sha256'
    for path in (listing, receipt, index, journal, reports/'inventory.tsv.gz'):
        if path.resolve() != path:
            raise ValueError('Unexpected selection link ' + str(path))
    if not receipt.exists() and (index.exists() or journal.exists()):
        raise ValueError('Missing selection digest for existing extraction')

    if listing.exists():
        with listing.open(encoding='utf-8') as stream:
            rows = (line.rstrip('\n').split('\t') for line in stream)
            selected = _checked_rows((name, int(size)) for size, name in rows)
    elif index.exists():
        # Older runs have a path digest and a complete index, but no TSV.
        with index.open() as stream:
            selected = _checked_rows((row[1], row[2]) for row in map(json.loads, stream))
    else:
        selected = npu_inputs(work) if group == 'npu' else resources(work)
        if group == 'declared':
            selected.update(select(work))
        selected = _checked_rows(selected.items())
    if not selected:
        raise ValueError('No missing selected inputs')
    checksum = digest(selected)
    if receipt.exists() and receipt.read_text().strip() != checksum:
        raise ValueError('Selection digest mismatch for ' + group)

    # The existing merge receipt covers names. Verify sizes and file types
    # independently against the original APFS inventory before reusing them.
    remaining = set(selected)
    with gzip.open(reports/'inventory.tsv.gz', 'rt') as stream:
        for line in stream:
            kind, size, name = line.rstrip('\n').split('\t')
            if name in selected:
                if name not in remaining or kind == 'symlink' or int(size) != selected[name]:
                    raise ValueError('Selection differs from inventory: ' + name)
                remaining.remove(name)
    if remaining:
        raise ValueError('Selected path absent from inventory: ' + min(remaining))
    if not listing.exists():
        _publish(listing, ''.join(f'{selected[name]}\t{name}\n' for name in sorted(selected)))
    if not receipt.exists():
        _publish(receipt, checksum + '\n')
    return selected
