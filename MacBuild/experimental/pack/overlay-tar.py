"""Apply the K518 system overlays to the PAX stream produced by ext4tar."""
import copy
import io
import posixpath
import shutil
import sys
import tarfile
import tempfile
import zipfile
from pathlib import Path
from xml.etree import ElementTree as ET

radio, init_rc = map(Path, sys.argv[1:])
network_files = ["rtw_core.ko", "rtw_8723d.ko", "rtw_8723x.ko", "rtw_sdio.ko",
                 "rtw_8723ds.ko"]
matrix = "system/etc/vintf/compatibility_matrix.device.xml"
manifest = "system/etc/vintf/manifest.xml"
ueventd = "system/etc/ueventd.rc"
props = "system/build.prop"
required = {matrix, manifest, ueventd, props}
modified = set()
seen = set()
reference = None

def update_text(name, data):
    if name in (matrix, manifest):
        parent, tag, value = (("sepolicy", "sepolicy-version", "29.0") if name == matrix
                              else ("vendor-ndk", "version", "29"))
        root = ET.fromstring(data)
        node = root.find(parent)
        if node is None:
            node = ET.SubElement(root, parent)
        if value in [el.text for el in node.findall(tag)]:
            return data
        ET.SubElement(node, tag).text = value
        return ET.tostring(root, encoding="utf-8")
    if name == ueventd:
        rule = b"/dev/mali0 0666 system system"
        return data if any(s.split() == rule.split() for s in data.splitlines()) else data + b"\n" + rule + b"\n"
    key = b"ro.lockscreen.disable.default="
    return b"\n".join([s for s in data.splitlines() if not s.startswith(key)] + [key+b"true", b""])

with tarfile.open(fileobj=sys.stdin.buffer, mode="r|", errors="surrogateescape") as source, \
     tarfile.open(fileobj=sys.stdout.buffer, mode="w|", format=tarfile.PAX_FORMAT,
                  errors="surrogateescape") as dest:
    for old in source:
        member = copy.copy(old)
        member.pax_headers = dict(old.pax_headers)
        name = posixpath.normpath(old.name)
        if name.startswith("/") or ".." in name.split("/") or name in seen:
            raise ValueError(f"Unexpected input path {name!r}")
        seen.add(name)
        data = source.extractfile(old) if old.isreg() else None
        if name in required:
            if data is None: raise ValueError(f"Expected regular file {name}")
            replacement = update_text(name, data.read())
            if name == ueventd: reference = copy.copy(old)
            member.size = len(replacement)
            member.pax_headers.pop("size", None)
            dest.addfile(member, io.BytesIO(replacement))
            modified.add(name)
        elif posixpath.dirname(name) == "system/apex" and name.endswith(".capex"):
            if data is None: raise ValueError(f"Expected regular file {name}")
            target = name[:-6]+".apex"
            if target in seen: raise ValueError(f"Duplicate {target}")
            seen.add(target)
            with tempfile.TemporaryFile() as temp:
                shutil.copyfileobj(data, temp)
                with zipfile.ZipFile(temp) as archive, archive.open("original_apex") as apex:
                    member.name = target
                    member.size = archive.getinfo("original_apex").file_size
                    member.pax_headers.pop("path", None)
                    member.pax_headers.pop("size", None)
                    dest.addfile(member, apex)
        else:
            dest.addfile(member, data)
    if modified != required or reference is None:
        raise ValueError(f"Missing K518 overlay inputs {required-modified}")
    label = reference.pax_headers["SCHILY.xattr.security.selinux"]
    def add(name, path=None):
        if name in seen:
            if path is None: return
            raise ValueError(f"Duplicate {name}")
        seen.add(name)
        member = tarfile.TarInfo(name)
        member.uid = member.gid = 0
        member.pax_headers = {"SCHILY.xattr.security.selinux": label}
        member.mtime = reference.mtime
        if path is None:
            member.type = tarfile.DIRTYPE
            member.mode = 0o755
            dest.addfile(member)
        else:
            member.mode = 0o644
            member.size = path.stat().st_size
            with path.open("rb") as f: dest.addfile(member, f)
    prefix = "system/etc/k518-wifi"
    add(prefix)
    for n in network_files: add(prefix+"/"+n,radio/n)
    for directory in ("lib", "lib/firmware", "lib/firmware/rtw88"):
        add(directory)
    add("lib/firmware/rtw88/rtw8723d_fw.bin", radio / "rtw88/rtw8723d_fw.bin")
    add("system/etc/init/k518-wifi.rc",init_rc)
