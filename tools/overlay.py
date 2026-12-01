"""Apply the exported checkout differences in a fresh pinned AOSP tree."""
import pathlib, shutil, subprocess, sys
root, changes = map(lambda s: pathlib.Path(s).resolve(), sys.argv[1:3])
for patch in sorted((changes / 'patches').rglob('*.patch')):
    project = patch.relative_to(changes / 'patches').as_posix()[:-6]
    subprocess.run(['git', '-C', str(root/project), 'apply', '--binary', str(patch)], check=True)

for source in sorted((changes / 'new').rglob('*')):
    if source.is_file():
        destination = root / source.relative_to(changes / 'new')
        destination.parent.mkdir(parents=True, exist_ok=True)
        if destination.exists() and destination.read_bytes() != source.read_bytes():
            raise SystemExit(f'Local file already exists: {destination}')
        shutil.copyfile(source, destination)
