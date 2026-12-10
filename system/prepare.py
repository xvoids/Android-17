"""Install K518 additions into a private copy of the just-built AOSP root."""
import os
import shutil
import sys
import zipfile
from pathlib import Path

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

# K518 uses the legacy device FCM and ships the VNDK 29 APEX.
vintf = etc / "vintf"
for name, destination in (
    ("compatibility_matrix.k518-legacy.xml", vintf),
    ("k518-vndk29.xml", vintf / "manifest"),
):
    source = Path(__file__).with_name(name)
    install(source, destination / name)

path = etc / "ueventd.rc"
if not any(line.split() == ["/dev/mali0", "0666", "system", "system"] for line in path.read_text().splitlines()):
    with path.open("a") as out:
        out.write("\n/dev/mali0 0666 system system\n")
path = system / "build.prop"
key = "ro.lockscreen.disable.default="
lines = [line for line in path.read_text().splitlines() if not line.startswith(key)]
path.write_text("\n".join([*lines, key + "true", ""]))

dest = etc / "k518-wifi"
# The kernel searches /lib/firmware directly during SDIO probe.
firmware = root / "lib/firmware/rtw88"
for directory in (dest, root / "lib", firmware.parent, firmware):
    directory.mkdir(exist_ok=True)
    set_metadata(directory, etc / "ueventd.rc")
for name in ["rtw_core.ko", "rtw_8723d.ko", "rtw_8723x.ko", "rtw_sdio.ko", "rtw_8723ds.ko"]:
    install(radio / name, dest / name)
install(radio / "rtw88/rtw8723d_fw.bin", firmware / "rtw8723d_fw.bin")
install(Path(__file__).with_name("k518-wifi.rc"), etc / "init/k518-wifi.rc")
