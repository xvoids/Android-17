import io,os,tarfile,subprocess,re,tempfile
from pathlib import Path
with tempfile.TemporaryDirectory(dir='.') as tmp:
 for f in re.findall(r'\{"system/[^"]+", "([^"]+)", [01]\}',Path(__file__).with_name('overlay-tar.c').read_text()):
  p=Path(tmp,f);p.parent.mkdir(parents=True,exist_ok=True);p.write_text('fixture')
 labels={'system/bin/mng-bootlog': 'logcat_exec', 'system/system_ext/bin/android17-mng': 'android17_mng_exec', 'system/system_ext/bin/qw1-tablet-boot': 'qw1_tablet_exec', 'system/system_ext/bin/qw1-tablet-setup': 'qw1_tablet_setup_exec', 'system/system_ext/bin/qw1-uart-cutover': 'android17_mng_bridge_guardian_exec', 'system/system_ext/bin/qw1-uart-guardian': 'android17_mng_bridge_guardian_exec'}
 rules=['plat_property_contexts','plat_sepolicy_and_mapping.sha256','plat_file_contexts','plat_sepolicy.cil','plat_seapp_contexts','plat_mac_permissions.xml','mapping/29.0.cil']
 ctx=Path(tmp,'ctx')
 for i,name in enumerate(rules):
  f=ctx/name; f.parent.mkdir(parents=True,exist_ok=True); f.write_text('fixture'+str(i))
 for omit in [None,*labels]:
  b=io.BytesIO()
  with tarfile.open(fileobj=b,mode='w') as t:
   root=tarfile.TarInfo('.');root.type=tarfile.DIRTYPE;root.uid=501;t.addfile(root)
   for name in ['system/build.prop','system/etc/ueventd.rc',*labels]+['system/etc/selinux/'+f for f in rules]:
    if name==omit:continue
    h=tarfile.TarInfo(name);h.size=2;h.mode=0o755;h.pax_headers={'SCHILY.xattr.security.selinux':'u:object_r:system_file:s0\0'}
    t.addfile(h,io.BytesIO(b'x\n'))
  r=subprocess.run(['./overlay-test',tmp,tmp,str(ctx/'plat_sepolicy.cil'),str(ctx/'plat_file_contexts')],input=b.getvalue(),env=dict(os.environ,K518_MNG_CONTEXTS=str(ctx)),capture_output=True)
  if omit:
   assert r.returncode and b'missing MNG' in r.stderr,r.stderr
   continue
  assert r.returncode==0,r.stderr
  with tarfile.open(fileobj=io.BytesIO(r.stdout)) as t:
   assert t.getmember('.').pax_headers['SCHILY.xattr.security.selinux']=='u:object_r:rootfs:s0\0'
   for name,typ in zip(rules,['property_contexts_file',None,'file_contexts_file',None,'seapp_contexts_file','mac_perms_file','sepolicy_file']):
    if typ:assert t.getmember('system/etc/selinux/'+name).pax_headers['SCHILY.xattr.security.selinux']=='u:object_r:'+typ+':s0\0'
   for name,label in labels.items():assert t.getmember(name).pax_headers['SCHILY.xattr.security.selinux']=='u:object_r:'+label+':s0\0'
   for f in rules:assert t.extractfile('system/etc/selinux/'+f).read()==Path(ctx,f).read_bytes()
 print('PASS 6 labels, 7 policy files, 6 missing-file tests')
