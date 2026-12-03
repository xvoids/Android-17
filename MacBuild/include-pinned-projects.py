"""Add selected projects from the full K518 manifest to the native checkout."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET

port = Path(__file__).resolve().parents[1]
aosp = Path(sys.argv[1]).resolve(strict=True)
paths = sorted(set(sys.argv[2:]))
if not paths:
    raise SystemExit("Pass at least one AOSP project path")
full = port / "default.xml"
projects = {
    project.get("path", project.get("name")): project
    for project in ET.parse(full).getroot().findall("project")
}
manifest = port / "macbuild-reduced.xml"
manifest_text = manifest.read_text()
manifest_paths = {
    project.get("path", project.get("name"))
    for project in ET.fromstring(manifest_text).findall("project")
}

def checkout(path):
    project = projects[path]
    revision = project.get("revision")
    target = aosp / path
    if not target.exists():
        target.parent.mkdir(parents=True, exist_ok=True)
        stage = Path(tempfile.mkdtemp(prefix="pinned-project.", dir=aosp.parent))
        subprocess.run(["git", "init", "-q", stage], check=True)
        subprocess.run(
            ["git", "-C", stage, "fetch", "--no-tags", "--depth=1",
             "https://android.googlesource.com/" + project.get("name"), revision],
            check=True,
        )
        subprocess.run(["git", "-C", stage, "checkout", "-q", "--detach", "FETCH_HEAD"], check=True)
        stage.rename(target)
    actual = subprocess.check_output(["git", "-C", target, "rev-parse", "HEAD"], text=True).strip()
    if actual != revision:
        raise SystemExit(f"{path}: expected {revision}, found {actual}")
    print(revision, path, flush=True)

if set(paths) - projects.keys():
    raise SystemExit(f"Unknown paths: {sorted(set(paths) - projects.keys())}")
with ThreadPoolExecutor(max_workers=4) as pool:
    list(pool.map(checkout, paths))
additions = [
    line for line in full.read_text().splitlines()
    if any(f'name="{projects[path].get("name")}"' in line for path in paths if path not in manifest_paths)
]
if additions:
    manifest.write_text(manifest_text.replace("</manifest>", "\n".join(additions) + "\n</manifest>"))
