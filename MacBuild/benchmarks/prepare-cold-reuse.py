"""Apply the byte-verified alias map to a cold Ninja graph for the pinned benchmark."""
import argparse
import json
from pathlib import Path
import runpy
import shlex
import sys


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("graph", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("workspace_out", type=Path)
    parser.add_argument("reuse_map", type=Path)
    parser.add_argument("benchmarks", type=Path)
    args = parser.parse_args()
    tool = runpy.run_path(str(args.benchmarks / "reduce-ninja.py"))
    witnesses = json.loads(args.reuse_map.read_text())
    if any(Path(name).is_absolute() or ".." in Path(name).parts
           for pair in witnesses.items() for name in pair):
        parser.error("alias entries must be relative to the workspace output directory")
    aliases = {
        bytes(args.workspace_out / duplicate):
        bytes(args.workspace_out / source)
        for duplicate, source in witnesses.items()
    }
    if len(aliases) != 316 or aliases.keys() & set(aliases.values()):
        parser.error("expected the verified 316-output alias plan without chains")
    if any(not name.endswith(b".o") or not source.endswith(b".o") for name, source in aliases.items()):
        parser.error("only verified Clang object outputs may be reused")

    helper = shlex.join([sys.executable, str(args.benchmarks / "reuse-object.py")]).encode()
    rule = b"""
rule k518_reuse
    command = """ + helper + b""" ${source} ${out}
    depfile = ${out}.d
    deps = gcc
    description = Reuse ${out}

"""
    rewritten = set()
    for path in sorted(args.graph.rglob("*.ninja")):
        result = args.output / path.relative_to(args.graph)
        result.parent.mkdir(parents=True, exist_ok=True)
        with path.open("rb") as stream, result.open("xb") as dest:
            if path.name == "combined-aosp_arm.ninja":
                dest.write(rule)
            for stanza in tool["statements"](stream):
                first = stanza[0]
                if first.startswith((b"include ", b"subninja ")):
                    dest.write(first.replace(bytes(args.graph)+b"/",bytes(args.output)+b"/",1))
                    continue
                if first.startswith(b"build "):
                    header = tool["logical_header"](stanza)
                    names = tool["outputs"](header)
                    chosen = names & aliases.keys()
                    if chosen:
                        if len(names) != 1:
                            parser.error("cannot alias an edge with additional outputs")
                        target = next(iter(chosen))
                        lhs, rhs = header.split(b":",1)
                        compiler, inputs = rhs.strip().split(maxsplit=1)
                        if compiler != b"g.cc.cc":
                            parser.error(f"{target.decode()} is not a plain Clang edge")
                        source = aliases[target]
                        dest.write(lhs+b": k518_reuse "+source+b" "+inputs+b"\n")
                        dest.write(b"    source = "+source+b"\n")
                        header_end = 0
                        while stanza[header_end].rstrip(b"\n").endswith(b"$"):
                            header_end += 1
                        skip_description = False
                        for line in stanza[header_end+1:]:
                            if skip_description or line.lstrip().startswith(b"description ="):
                                skip_description = line.rstrip(b"\n").endswith(b"$")
                            else:
                                dest.write(line)
                        rewritten.add(target)
                        continue
                dest.writelines(stanza)
    if rewritten != aliases.keys():
        parser.error(f"found {len(rewritten)} of {len(aliases)} verified aliases")
    print(f"Replaced {len(rewritten)} identical object compilations in the cold graph.")


if __name__ == "__main__":
    main()
