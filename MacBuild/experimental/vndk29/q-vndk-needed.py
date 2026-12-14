#!/usr/bin/env python3
"""Compare ELF DT_NEEDED edges by library basename."""
import argparse
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import re
import subprocess

NEEDED = re.compile(r"\(NEEDED\).*?\[([^\]]+)\]")


def dependencies(readelf, path):
    dynamic = subprocess.check_output(
        [readelf, "--dynamic", str(path)], text=True
    )
    return set(NEEDED.findall(dynamic))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("readelf")
    parser.add_argument("reference", type=Path)
    parser.add_argument("candidate_list", type=Path)
    args = parser.parse_args()
    reference = {p.name: p for p in args.reference.glob("*.so") if p.is_file()}
    candidates = {}
    for line in args.candidate_list.read_text().splitlines():
        p = Path(line)
        if p.name in candidates:
            parser.error(f"duplicate candidate: {p.name}")
        candidates[p.name] = p

    def compare(name):
        baseline = dependencies(args.readelf, reference[name])
        path = candidates.get(name)
        if path is None or not path.is_file():
            return name, "missing", ",".join(sorted(baseline)), ""
        actual = dependencies(args.readelf, path)
        return (
            name, "match" if baseline == actual else "diff",
            ",".join(sorted(baseline - actual)), ",".join(sorted(actual - baseline)),
        )

    print("library\tstatus\treference_only_needed\tcandidate_only_needed")
    with ThreadPoolExecutor(max_workers=6) as pool:
        for row in pool.map(compare, sorted(reference)):
            print("\t".join(row))
    unmatched = candidates.keys() - reference.keys()
    if unmatched:
        parser.error("candidates absent from reference: " + ", ".join(sorted(unmatched)))


if __name__ == "__main__":
    main()
