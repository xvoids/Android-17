from pathlib import Path
import tempfile,subprocess
with tempfile.TemporaryDirectory(dir='.') as tmp:
 d=Path(tmp).resolve()
 s=Path('installer.sh').read_text()
 dev=d/'sys'
 start=s.index('hash()')
 guard=b'END_OF_SYSTEM'*4096
 dev.write_bytes(Path('old').read_bytes()+guard)
 s='set -eu\nbb=""\ndev='+str(dev)+'\nresult='+str(d/'status')+'\n'+s[start:].replace('/tmp/k518delta',str(d/'delta'))
 subprocess.run(['bash'],input=s.encode(),check=True,stderr=subprocess.DEVNULL)
 assert dev.read_bytes()==Path('new').read_bytes()+guard
 print((d/'status').read_text())
