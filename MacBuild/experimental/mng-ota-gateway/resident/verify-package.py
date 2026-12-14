"""Verify the detached and embedded signatures against the same pinned certificate."""
import hashlib,struct,subprocess,tempfile,sys
from pathlib import Path
def run(*a, data=None):
 return subprocess.run(['openssl',*a],input=data,stdout=subprocess.PIPE,check=True).stdout
def verify(package,sig,cert):
 raw=Path(package).read_bytes()
 if not 28<=len(raw)<=32*1024*1024: raise ValueError("size")
 size,marker,comment=struct.unpack('<HHH',raw[-6:])
 if marker!=65535 or not 6<size<=comment<=len(raw)-22:raise ValueError("footer")
 end=len(raw)-comment-22
 if struct.unpack_from('<H',raw,end+20)[0]!=comment:raise ValueError('comment length')
 if raw.find(b'PK\x05\x06',end)!=end or b'PK\x05\x06' in raw[end+4:]:raise ValueError('EOCD')
 key=run('x509','-in',cert,'-pubkey','-noout')
 if hashlib.sha256(run('pkey','-pubin','-outform','DER',data=key)).hexdigest()!='f8db3d2bf1bd483c95ab9c82927267d5560ad58df7bfc9f1f375ed870378833f':raise ValueError('untrusted signer')
 with tempfile.TemporaryDirectory(dir='.') as tmp:
  p=Path(tmp)
  (p/'key').write_bytes(key)
  run('dgst','-sha256','-verify',p/'key','-signature',sig,data=raw)
  (p/'content').write_bytes(raw[:end+20])
  out=run('cms','-verify','-binary','-inform','DER','-nointern','-certfile',cert,'-noverify','-content',p/'content',data=raw[-size:-6])
  if out!=raw[:end+20]:raise ValueError('content')
 print(hashlib.sha256(raw).hexdigest())
if __name__=='__main__':verify(*sys.argv[1:])
