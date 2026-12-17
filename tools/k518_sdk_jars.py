"""Read SDK JARs in segment order, optionally retiring verified parts as they become unused."""
from bisect import bisect_right
from pathlib import Path
import gzip
import hashlib
import os
import stat
import tempfile
import zipfile

import pyfsapfs
from k518_definitions import digest
from k518_dmg import Partition, stamp


def extract(root, retire=False):
    reports = root/'reports'
    parts = root/'parts'
    paths = {}
    with gzip.open(reports/'inventory.tsv.gz','rt') as stream:
        for row in stream:
            _,size,name = row.rstrip('\n').split('\t')
            if name.startswith('prebuilts/sdk/') and name.endswith('.jar') and name.count('/')==4:
                paths[name] = int(size)
    if digest(paths)!='ec8532171aca6e011269ff68a01ec554f69e805efd4f8879c3f1c17896706469':
        raise ValueError('Unexpected SDK JAR list')
    partition = Partition(parts)
    segments = [partition.segment(i) for i in range(1,41)]
    stamps = [stamp(p) for p in segments]
    container = pyfsapfs.open_file_object(partition)
    volume, = container.volumes
    records = []
    for name,size in paths.items():
        entry = volume.get_file_entry_by_path('/platform/'+name)
        if (not entry or entry.name!=Path(name).name or not stat.S_ISREG(entry.file_mode)
                or size!=entry.size or entry.has_extended_attribute_by_name('com.apple.decmpfs')):
            raise ValueError('Unexpected JAR entry '+name)
        extents = [entry.get_extent(i) for i in range(entry.number_of_extents)]
        if (not extents or sum(n for _,n,_ in extents)<size or
                any(flags or off<0 or off+n>partition.size for off,n,flags in extents)):
            raise ValueError('Invalid extents '+name)
        first = len(segments)
        for off,n,_ in extents:
            for i in range(bisect_right(partition.starts,off)-1,bisect_right(partition.starts,off+n-1)):
                kind,_,offset,_ = partition.runs[i]
                if kind!=2:
                    first = min(first,offset//(1<<29))
        if first>=len(segments):
            raise ValueError('No backing data '+name)
        records.append((first,name,extents))
    print('Indexed SDK jars',len(records),'bytes',sum(paths.values()),flush=True)
    retired = 0
    cache = ()
    if retire and os.getenv('K518_SEGMENT_FDS'):
        import json
        import time
        from k518_segment_cache import EARLY, descriptors, transfer
        cache = descriptors()
        receipts = json.loads((reports/'verified-kit.json').read_text())
    cache_ms = 0

    def release(stop):
        nonlocal retired, cache_ms
        while retire and retired<stop:
            p = segments[retired]
            if stamp(p)!=stamps[retired] or p.stat().st_nlink!=1:
                raise ValueError('Changed segment '+p.name)
            if not cache:
                p.unlink()
            elif retired < EARLY:
                start = time.monotonic_ns()
                transfer(p, cache[retired], receipts[p.name][0], stamps[retired])
                cache_ms += (time.monotonic_ns()-start)//10**6
            retired += 1

    with (reports/'sdk-jars.sha256.tmp').open('w') as sums:
        for i,(first,name,extents) in enumerate(sorted(records),1):
            release(first)
            dest = root/'sdk-jars'/name
            if dest.resolve()!=dest:
                raise ValueError('Unsafe path '+name)
            dest.parent.mkdir(parents=True,exist_ok=True)
            with tempfile.NamedTemporaryFile(dir=dest.parent) as out:
                sha = hashlib.sha256()
                for off,n,_ in extents:
                    partition.seek(off)
                    left = min(n,paths[name]-out.tell())
                    while left:
                        chunk = partition.read(min(left,1<<20))
                        if not chunk:
                            raise ValueError('Short extent '+name)
                        out.write(chunk)
                        sha.update(chunk)
                        left -= len(chunk)
                if out.tell()!=paths[name]:
                    raise ValueError('Short JAR '+name)
                out.flush()
                with zipfile.ZipFile(out.name) as archive:
                    if archive.testzip() is not None:
                        raise ValueError('Invalid JAR CRC '+name)
                if dest.exists():
                    with dest.open('rb') as current:
                        if hashlib.file_digest(current,'sha256').digest()!=sha.digest():
                            raise ValueError('JAR mismatch '+name)
                else:
                    os.fchmod(out.fileno(),0o644)
                    os.link(out.name,dest)
            print(sha.hexdigest(),name,sep='  ',file=sums)
            if i%100==0:
                print('SDK jars',i,'retired segments',retired,flush=True)
    (reports/'sdk-jars.sha256.tmp').replace(reports/'sdk-jars.sha256')
    release(len(segments))
    if cache:
        print('Cached initial segments', EARLY, 'duration_ms', cache_ms,
              'bytes', sum(x[2] for x in stamps[:EARLY]), flush=True)


if __name__=='__main__':
    import sys
    extract(Path(sys.argv[1]).resolve())
