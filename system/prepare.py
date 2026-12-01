"""Install K518 additions into a private copy of the just-built AOSP root."""
import os
import shutil
import sys
import zipfile
from pathlib import Path
from xml.etree import ElementTree as ET

root, radio = map(Path, sys.argv[1:])
system = root / "system"
etc = system / "etc"


def set_metadata(path, source):
    os.chown(path, 0, 0)
    path.chmod(0o755 if path.is_dir() else 0o644)
    os.setxattr(path, "security.selinux", os.getxattr(source, "security.selinux"))


def install(path, destination):
    shutil.copyfile(path, destination)
    set_metadata(destination, etc / "ueventd.rc")


for capex in (system / "apex").glob("*.capex"):
    dest = capex.with_suffix(".apex")
    with zipfile.ZipFile(capex) as archive, archive.open("original_apex") as data, dest.open("xb") as target:
        shutil.copyfileobj(data, target)
    set_metadata(dest, capex)
    capex.unlink()

# Keep AOSP's other supported versions and generated VINTF entries.
for name, parent, tag, value in [
    ("compatibility_matrix.device.xml", "sepolicy", "sepolicy-version", "29.0"),
    ("manifest.xml", "vendor-ndk", "version", "29"),
]:
    path = etc / "vintf" / name
    tree = ET.parse(path)
    node = tree.getroot().find(parent)
    if node is None:
        node = ET.SubElement(tree.getroot(), parent)
    if value not in [el.text for el in node.findall(tag)]:
        ET.SubElement(node, tag).text = value
        tree.write(path, encoding="utf-8")

path = etc / "ueventd.rc"
if not any(line.split() == ["/dev/mali0", "0666", "system", "system"] for line in path.read_text().splitlines()):
    with path.open("a") as out:
        out.write("\n/dev/mali0 0666 system system\n")
path = system / "build.prop"
key = "ro.lockscreen.disable.default="
lines = [line for line in path.read_text().splitlines() if not line.startswith(key)]
path.write_text("\n".join([*lines, key + "true", ""]))

dest = etc / "k518-wifi"
for directory in (dest, dest / "rtw88"):
    directory.mkdir(exist_ok=True)
    set_metadata(directory, etc / "ueventd.rc")
for name in ["rtw_core.ko", "rtw_8723d.ko", "rtw_8723x.ko", "rtw_sdio.ko", "rtw_8723ds.ko", "rtw88/rtw8723d_fw.bin"]:
    install(radio / name, dest / name)
install(Path(__file__).with_name("k518-wifi.rc"), etc / "init/k518-wifi.rc")
