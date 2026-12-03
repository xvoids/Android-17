#!/usr/bin/env python3
"""Retain the original Ninja rules for the recorded 604-target dependency graph."""

import argparse
from pathlib import Path
import re


NODE = re.compile(rb'^"[^"]+" \[label="([^"]*)"([^\]]*)\]')
EDGE_RULE = re.compile(rb' -> "[^"]+" \[label=" ([^"]+)"\]')
COLON = re.compile(rb"(?<!\$):")


def read_graph(dot):
    paths = set()
    rules = set()
    with dot.open("rb") as stream:
        for line in stream:
            if node := NODE.match(line):
                label, attributes = node.groups()
                if b"shape=ellipse" in attributes:
                    rules.add(label)
                else:
                    paths.add(label)
            elif edge := EDGE_RULE.search(line):
                rules.add(edge[1])
    return paths, rules


def logical_header(lines):
    header = lines[0].rstrip(b"\n")
    for line in lines[1:]:
        if not header.endswith(b"$"):
            break
        header = header[:-1] + line.lstrip().rstrip(b"\n")
    return header


def statements(stream):
    section = []
    continued = False
    for line in stream:
        if line[:1] not in {b" ", b"\t", b"\n", b""} and not continued:
            if section:
                yield section
            section = []
        section.append(line)
        trailing = line.rstrip(b"\n")
        dollars = len(trailing) - len(trailing.rstrip(b"$"))
        continued = dollars % 2 == 1
    if section:
        yield section


def outputs(header):
    output_line = COLON.split(header[6:], maxsplit=1)[0]
    return set(output_line.split()) - {b"|"}


def reduce_graph(entry, original_out, destination, paths, rules):
    files = set()
    retained = set()
    validators = set()
    original_prefix = bytes(original_out)
    new_prefix = bytes(destination)

    def visit(path):
        if path in files:
            return
        files.add(path)
        result = destination / path.relative_to(original_out)
        result.parent.mkdir(parents=True, exist_ok=True)
        with path.open("rb") as original, result.open("xb") as reduced:
            for stanza in statements(original):
                first = stanza[0]
                if first.startswith(b"build "):
                    header = logical_header(stanza)
                    names = outputs(header)
                    if not paths.intersection(names):
                        continue
                    retained.update(names)
                    _, marker, validation_inputs = header.partition(b" |@ ")
                    if marker:
                        validators.update(validation_inputs.split())
                elif first.startswith(b"rule "):
                    if first.split()[1] not in rules:
                        continue
                elif first.startswith((b"default ", b"#")):
                    continue
                elif first.startswith((b"subninja ", b"include ")):
                    if len(stanza[0].split()) != 2:
                        raise ValueError(f"{path}: unsupported include {first!r}")
                    include_name = stanza[0].split()[1].decode()
                    source = Path(include_name)
                    if not source.is_absolute() or not source.is_relative_to(original_out):
                        raise ValueError(f"{path}: unsupported include {include_name!r}")
                    reduced.write(first.replace(original_prefix, new_prefix, 1))
                    visit(source)
                    continue
                reduced.writelines(stanza)
    visit(entry)
    return retained, files, validators


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out", type=Path, help="directory with the original combined-aosp_arm.ninja")
    parser.add_argument("dot", type=Path, help="Ninja -t graph of the 604 targets")
    parser.add_argument("targets", type=Path, help="exact Ninja output paths")
    parser.add_argument("destination", type=Path, help="new directory for reduced Ninja files")
    parser.add_argument("--validation-targets", type=Path, help="write additional Ninja validation targets")
    args = parser.parse_args()
    out = args.out.resolve()
    destination = args.destination.resolve()
    targets = set(args.targets.read_bytes().splitlines())
    if len(targets) != 604:
        parser.error("expected 604 distinct targets")
    paths, rules = read_graph(args.dot)
    if not targets <= paths:
        parser.error("not all selected targets occur in the recorded graph")
    destination.mkdir()
    kept, files, validators = reduce_graph(out / "combined-aosp_arm.ninja", out, destination, paths, rules)
    unresolved = validators - kept
    if args.validation_targets is not None:
        with args.validation_targets.open("xb") as manifest:
            for validator in sorted(unresolved):
                manifest.write(validator + b"\n")
    missing = targets - kept
    if missing:
        parser.error(f"missed {len(missing)} selected outputs, for example {min(missing).decode()}")
    print(f"Retained {len(kept)} output paths across {len(files)} Ninja files.")
    if unresolved:
        print(f"Add {len(unresolved)} validation targets to Ninja -t graph and reduce again.")


if __name__ == "__main__":
    main()
