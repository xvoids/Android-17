#!/usr/bin/env python3
"""Read recorded C/C++ dependencies for the cold graph's output paths."""

import argparse
from pathlib import Path
import re
import struct


def dependencies(log, targets):
    uint = struct.Struct("<I")
    paths = []
    matches = {}
    with log.open("rb") as stream:
        if stream.read(16) != b"# ninjadeps\n" + uint.pack(4):
            raise ValueError(f"{log}: unsupported Ninja dependency log format")
        while length_field := stream.read(uint.size):
            word, = uint.unpack(length_field)
            length = word & 0x7FFFFFFF
            if length < 4 or length % 4:
                raise ValueError(f"{log}: invalid record size {length}")
            record = stream.read(length)
            if len(record) != length:
                raise ValueError(f"{log}: truncated record")
            if word & 0x80000000:
                if length < 12:
                    raise ValueError(f"{log}: invalid dependency record")
                output, = uint.unpack_from(record)
                if paths[output] in targets:
                    matches[output] = tuple(node for node, in struct.iter_unpack("<I", record[12:]))
            else:
                checksum, = uint.unpack(record[-4:])
                if checksum != (~len(paths) & 0xFFFFFFFF):
                    raise ValueError(f"{log}: node checksum mismatch")
                paths.append(record[:-4].rstrip(b"\0"))
    return {paths[index] for indices in matches.values() for index in indices}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("log", type=Path)
    parser.add_argument("dot", type=Path)
    args = parser.parse_args()
    pattern = re.compile(rb'^"[^"]+" \[label="([^"]*)"([^\]]*)\]')
    with args.dot.open("rb") as graph:
        outputs = {
            node[1] for line in graph
            if (node := pattern.match(line)) and b"shape=ellipse" not in node[2]
        }
    for path in sorted(dependencies(args.log, outputs)):
        print(path.decode())


if __name__ == "__main__":
    main()
