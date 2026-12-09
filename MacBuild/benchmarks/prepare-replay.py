#!/usr/bin/env python3
"""Replay the exact ARMv7 compiler commands from a prepared Darwin graph."""

import argparse
from collections import defaultdict
import hashlib
from pathlib import Path
import re
import shlex
import sys


APEX_MACROS = frozenset({
    "-D__ANDROID_APEX__",
    "-D__LIBLOG_API__=10000",
    "-D__LIBVNDKSUPPORT_API__=10000",
    "-D__LIBBINDER_NDK_API__=10000",
})


def selected_dependencies(dot, targets):
    label_pattern = re.compile(r'^"([^"]+)" \[label="([^"]+)"')
    edge_pattern = re.compile(r'^"([^"]+)" -> "([^"]+)"')
    selected = set(targets)
    nodes = {}
    parents = defaultdict(set)
    with dot.open() as stream:
        for line in stream:
            if label := label_pattern.match(line):
                node, path = label.groups()
                if path in selected:
                    nodes[node] = path
            elif edge := edge_pattern.match(line):
                parent, child = edge.groups()
                parents[child].add(parent)
    if set(nodes.values()) != selected or len(nodes) != len(targets):
        raise ValueError("the DOT graph must contain exactly one node per selected target")

    dependencies = {}
    for root, target in nodes.items():
        required = set()
        visited = set()
        waiting = list(parents[root])
        while waiting:
            node = waiting.pop()
            if node in visited:
                continue
            visited.add(node)
            if node in nodes:
                required.add(nodes[node])
            else:
                waiting.extend(parents[node] - visited)
        dependencies[target] = required
    return dependencies


def verified_duplicates(targets, commands, allow_apex_macros):
    groups = defaultdict(list)
    ignored = APEX_MACROS if allow_apex_macros else frozenset()
    for target, command in zip(targets, commands, strict=True):
        depfile = Path(target + ".d")
        if not target.endswith(".o") or not depfile.is_file():
            continue
        data = depfile.read_bytes()
        header = (target + ":").encode()
        if not data.startswith(header):
            continue
        with Path(target).open("rb") as obj:
            checksum = hashlib.file_digest(obj, "sha256").digest()
        arguments = shlex.split(command)
        if not any(arg.endswith(("/clang", "/clang++")) for arg in arguments):
            continue
        normalized = tuple(arg.replace(target, "{output}") for arg in arguments if arg not in ignored)
        groups[checksum, data[len(header):], normalized].append(target)
    return {duplicate: group[0] for group in groups.values() for duplicate in group[1:]}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("targets", type=Path, help="the 604 paths in Ninja argument order")
    parser.add_argument("commands", type=Path, help="Ninja -t commands -s output")
    parser.add_argument("dot", type=Path, help="Ninja -t graph output for the same targets")
    parser.add_argument("scratch", type=Path, help="new directory for the replay graph and logs")
    parser.add_argument("--reuse", default="none", choices=("none", "exact", "verified-apex"))
    args = parser.parse_args()
    targets = args.targets.read_text().splitlines()
    commands = args.commands.read_text().splitlines()
    if len(set(targets)) != 604 or len(targets) != len(commands):
        parser.error("expected 604 distinct targets and one command per target")
    if any(not target.startswith("/") or re.search(r'[\s$:#|]', target) for target in targets):
        parser.error("target paths must be unescaped absolute Ninja paths")
    if any(target not in command for target, command in zip(targets, commands, strict=True)):
        parser.error("command order does not match the target list")

    scratch = args.scratch.resolve()
    if re.search(r'[\s$:#|]', str(scratch)):
        parser.error("scratch must be an unescaped absolute Ninja path")
    edges = selected_dependencies(args.dot, targets)
    duplicates = {} if args.reuse == "none" else verified_duplicates(
        targets, commands, args.reuse == "verified-apex"
    )
    scratch.mkdir()
    with (scratch / "build.ninja").open("x") as graph, (scratch / "before.sha256").open("x") as before:
        print("builddir =", scratch, file=graph)
        helper = Path(__file__).with_name("reuse-object.py").resolve()
        for index, (target, command) in enumerate(zip(targets, commands, strict=True)):
            with Path(target).open("rb") as obj:
                print(f"{hashlib.file_digest(obj, 'sha256').hexdigest()}  {target}", file=before)
            description = "Compile"
            if target in duplicates:
                source = duplicates[target]
                edges[target].add(source)
                command = shlex.join([sys.executable, str(helper), source, target])
                description = "Reuse"
            escaped = command.strip().replace("$", "$$")
            requirements = " ".join(sorted(edges[target]))
            print(f"rule edge{index}\n  command = {escaped}\n  description = {description} {target}", file=graph)
            print(f"build {target}: edge{index} {requirements}", file=graph)
        print("build benchmark: phony", *targets, file=graph)
    print(f"{len(targets)} outputs, {len(duplicates)} reused")


if __name__ == "__main__":
    main()
