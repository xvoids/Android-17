import struct
def crc(data):
 c=0xffffffff
 for b in data:
  c ^= b
  for _ in range(8): c=(c>>1)^(0x82f63b78 if c&1 else 0)
 return c
def check(b):
 assert struct.unpack_from('<I',b,1028)[0]==crc(b[1024:1028]+bytes(4)+b[1032:])
a=open('old','rb').read(4096); check(a)
with open('sys','r+b') as f:
 b=bytearray(f.read(4096));check(b)
 assert a[2336:2340]==bytes.fromhex('05000200') and b[2336:2340]==bytes.fromhex('01000200')
 assert a[2344:2352]==b[2344:2352]==struct.pack('<Q',683)
 f.seek(struct.unpack_from('<I',b,2352)[0]*4096)
 d=f.read(683)
 assert d[432:]==a[2416+432:2416+683]
 b[2336:2416]=a[2336:2416]; b[2416:2416+683]=d
 b[1028:1032]=bytes(4);struct.pack_into('<I',b,1028,crc(b[1024:]));check(b)
 f.seek(0);f.write(b)
