#!/usr/bin/env python3
"""Stage the VNDK 29 payload from a build's ARMv7 shared libraries."""
import argparse
import csv
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("metadata", type=Path)
    parser.add_argument("libraries", type=Path, help="directory of compiled ARMv7 libraries")
    parser.add_argument("conv_apex_manifest", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--target-manifest", type=Path)
    parser.add_argument("--compiler-rt", type=Path)
    args = parser.parse_args()
    if bool(args.target_manifest) != bool(args.compiler_rt):
        parser.error("--target-manifest and --compiler-rt must be supplied together")
    metadata = json.loads(args.metadata.read_text())
    names = metadata["library_files"]
    if len(names) != 251 or len(set(names)) != len(names):
        parser.error("expected 251 distinct VNDK libraries")
    libraries = {name: args.libraries / name for name in names}
    if args.target_manifest:
        with args.target_manifest.open(newline="") as stream:
            targets = list(csv.DictReader(stream, delimiter="\t"))
        if len(targets) != len(names) or {row["library"] for row in targets} != set(names):
            parser.error("build target inventory differs from payload inventory")
        for row in targets:
            name = row["library"]
            relative = Path(row["output_relative_to_soong"])
            if row["producer"] == "compiler-rt" and not row["output_relative_to_soong"]:
                libraries[name] = args.compiler_rt / name
            elif (row["producer"] == "soong" and relative.parts
                  and relative.parts[0] == ".intermediates"
                  and ".." not in relative.parts and relative.name == name):
                libraries[name] = args.libraries / relative
            else:
                parser.error(f"unexpected producer or output path for {name}")
    if args.output.exists() or args.output.is_symlink():
        parser.error("output already exists")

    with tempfile.TemporaryDirectory(dir=args.output.parent, prefix=".vndk29-stage.") as tmp:
        work = Path(tmp)
        stage = work / "payload"
        (stage / "lib").mkdir(parents=True)
        (stage / "etc").mkdir()
        for name in names:
            if not re.fullmatch(r"[a-zA-Z0-9_+.@-]+\.so", name):
                parser.error(f"invalid library name: {name}")
            library = libraries[name]
            with library.open("rb") as stream:
                header = stream.read(20)
            if (header[:6] != b"\x7fELF\x01\x01" or
                    header[16:20] != b"\x03\x00\x28\x00"):
                parser.error(f"expected a little-endian ARM ELF32 shared library: {library}")
            shutil.copyfile(library, stage / "lib" / name)
        for name, contents in metadata["lists"].items():
            if not re.fullmatch(r"(llndk|vndk(core|private|product|sp))\.libraries\.29\.txt", name):
                parser.error(f"invalid library list name: {name}")
            (stage / "etc" / name).write_text(contents)
        manifest = work / "apex_manifest.json"
        manifest.write_text(json.dumps(metadata["manifest"]))
        subprocess.run(
            [str(args.conv_apex_manifest.resolve()), "proto", str(manifest),
             "-o", str(stage / "apex_manifest.pb")],
            check=True,
        )
        stage.rename(args.output)


if __name__ == "__main__":
    main()
