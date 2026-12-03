#!/usr/bin/env python3
"""Prepare a fresh ARMv7 benchmark using an existing Darwin build graph."""

import argparse
import json
from pathlib import Path
import subprocess


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path, help="existing Soong OUT_DIR")
    parser.add_argument("scratch", type=Path, help="new directory for Ninja's benchmark metadata")
    args = parser.parse_args()
    out = args.out.resolve()
    scratch = args.scratch.resolve()

    reference = Path(__file__).with_name("linux-armv7-ms.json")
    targets = sorted(str(out / "soong/.intermediates" / name) for name in json.loads(reference.read_text()))
    if len(targets) != 604:
        parser.error("the Linux reference must contain exactly 604 outputs")

    graph = (out / "combined-aosp_arm.ninja").read_text()
    graph_lines = graph.splitlines(keepends=True)
    builddir_lines = [index for index, line in enumerate(graph_lines) if line.startswith("builddir = ")]
    if len(builddir_lines) != 1:
        parser.error("expected exactly one builddir in the combined Ninja graph")

    scratch.mkdir()
    graph_lines[builddir_lines[0]] = f"builddir = {scratch}\n"
    (scratch / "graph.ninja").write_text("".join(graph_lines))
    (scratch / "targets.txt").write_text("\n".join(targets) + "\n")

    ninja_deps = out / ".ninja_deps"
    if ninja_deps.is_file():
        subprocess.run(["/bin/cp", "-c", ninja_deps, scratch / ".ninja_deps"], check=True)

    ninja_log = out / ".ninja_log"
    if ninja_log.is_file():
        target_set = {target.encode() for target in targets}
        with ninja_log.open("rb") as source, (scratch / ".ninja_log").open("xb") as dest:
            for line in source:
                fields = line.rstrip(b"\n").split(b"\t")
                if len(fields) != 5 or fields[3] not in target_set:
                    dest.write(line)



if __name__ == "__main__":
    main()
