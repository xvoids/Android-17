from pathlib import Path
src=Path('../../next/delta.py').read_text()
import hashlib
def sha(f): return hashlib.file_digest(open(f,'rb'),'sha256').hexdigest()
src=src.replace('640d7b4b887861e785872fd07a444361961546e8e5003921b2c152a3c2ede037',sha('new')).replace('42288f27ba91a2fc312c92501aab6fa6d0262964d2e3398b62e8db2b96946440',sha('old')).replace('len(blocks)<128','len(blocks)<128')
src=src[:src.index('for i in reversed(blocks):')]+'''groups=[]
for i in blocks:
 if groups and groups[-1][0]!=0 and sum(groups[-1])==i and groups[-1][1]<128:groups[-1][1]+=1
 else:groups.append([i,1])
print(groups)
for i,n in reversed(groups):
 s=slice(4096*i,4096*(i+n))
 script+=f"""$bb dd if="$dev" of=old{i} bs=4096 skip={i} count={n}
echo '{sha(a[s])}  old{i}' | $bb sha256sum -c -
$bb base64 -d >new{i} <<'ENDDATA'
{base64.encodebytes(b[s]).decode()}ENDDATA
echo '{sha(b[s])}  new{i}' | $bb sha256sum -c -
"""
'''+src[src.index('script+=""\nwrite_set'.replace('=""','="""')):]
src=src.replace('seek=$i count=1','seek=$i').replace('map(str,reversed(blocks))','[str(i) for i,n in reversed(groups)]').replace('set -eu','set -eu\nexport TMPDIR=/tmp')
Path('delta.py').write_text(src)
