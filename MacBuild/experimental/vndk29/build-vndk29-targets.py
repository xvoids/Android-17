#!/usr/bin/env python3
"""Build the VNDK 29 ARMv7 libraries from a generated Soong Ninja graph."""
import argparse
import csv
from pathlib import Path
import subprocess


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("manifest", type=Path)
    parser.add_argument("source", type=Path)
    parser.add_argument("soong_out", type=Path)
    parser.add_argument("graph", type=Path)
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()
    with args.manifest.open(newline="") as stream:
        modules = list(csv.DictReader(stream, delimiter="\t"))
    names = {row["library"] for row in modules}
    if len(modules) != 251 or len(names) != 251:
        parser.error("expected 251 unique library entries")
    targets = []
    runtimes = 0
    for row in modules:
        name, producer = row["library"], row["producer"]
        relpath = Path(row["output_relative_to_soong"])
        if producer == "compiler-rt" and not row["output_relative_to_soong"]:
            runtimes += 1
        elif (producer == "soong" and relpath.parts
              and relpath.parts[0] == ".intermediates"
              and ".." not in relpath.parts and relpath.name == name):
            targets.append(str(args.soong_out.resolve() / relpath))
        else:
            parser.error(f"unexpected producer or output path for {name}")
    if len(targets) != 248 or runtimes != 3:
        parser.error("expected 248 Soong targets and 3 compiler-rt targets")
    cmd = ["ninja", "-f", str(args.graph.resolve())]
    if args.dry_run:
        cmd.append("-n")
    subprocess.run(cmd + targets, cwd=args.source, check=True)


if __name__ == "__main__":
    main()
