#!/usr/bin/env python3
"""Select ARMv7 vendor shared library build targets from Ninja's target list."""
import argparse
from pathlib import Path
import sys


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("target_list", type=Path, help="output of ninja -t targets all")
    parser.add_argument("library_names", type=Path, help="one required .so basename per line")
    args = parser.parse_args()
    names = set(args.library_names.read_text().splitlines())
    if not names or any(Path(name).name != name or not name.endswith(".so") for name in names):
        parser.error("expected a nonempty list of shared library basenames")
    choices = {}
    with args.target_list.open() as targets:
        for line in targets:
            path, separator, rule = line.rstrip("\n").rpartition(": ")
            if not separator or rule != "g.cc.strip":
                continue
            target = Path(path)
            if target.name not in names or target.parent.name != "android_arm_armv7-a-neon_vendor_shared":
                continue
            prior = choices.setdefault(target.name, path)
            if prior != path:
                sys.exit(f"Ambiguous ARMv7 vendor target: {target.name}")
    missing = names - choices.keys()
    if missing:
        sys.exit("Missing ARMv7 vendor targets:\n" + "\n".join(sorted(missing)))
    print("\n".join(choices[name] for name in sorted(names)))


if __name__ == "__main__":
    main()
