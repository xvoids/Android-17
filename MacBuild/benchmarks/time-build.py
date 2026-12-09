"""Measure a fresh build and compare matching K518 ARMv7 compiler outputs."""
import argparse
import collections
import json
from pathlib import Path
import shutil
import statistics
import subprocess
import time

# Keep representative device compilations small enough to inspect and version.
MODULES = ("/external/rust/android-crates-io/crates/memchr/", "/frameworks/native/libs/binder/",
           "/system/libbase/", "/system/core/libutils/")


def collect(log):
    durations = collections.defaultdict(list)
    if log.exists():
        with log.open(errors="replace") as stream:
            for line in stream:
                row = line.rstrip("\n").split("\t")
                if len(row) != 5:
                    continue
                start, end, _, output, _ = row
                _, marker, key = output.partition("/.intermediates/")
                if (marker and "/android_arm_armv7-a-neon" in key
                        and any(module in "/" + key for module in MODULES)
                        and key.endswith((".o", ".rlib")) and start.isdecimal() and end.isdecimal()):
                    durations[key].append(int(end) - int(start))
    return durations


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--build-volume", type=Path, help="sample the build filesystem")
    parser.add_argument("--host-volume", type=Path, help="sample the physical host filesystem")
    parser.add_argument("mode", choices=["snapshot", "run", "resume"])
    parser.add_argument("ninja_log", type=Path)
    parser.add_argument("reference", type=Path)
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args()
    if args.mode == "snapshot":
        with args.reference.open("x") as out:
            json.dump(collect(args.ninja_log), out, sort_keys=True, indent=1)
        return 0
    if not args.command:
        parser.error("run and resume require a build command")
    existing = set(collect(args.ninja_log))
    if args.mode == "run" and existing:
        parser.error("run requires an OUT_DIR without prior measured ARMv7 outputs")
    reference = json.loads(args.reference.read_text())
    volumes = {name: path for name, path in (("build", args.build_volume), ("host", args.host_volume))
               if path is not None}
    initial_usage = {name: shutil.disk_usage(path) for name, path in volumes.items()}
    peak_usage = {name: usage.used for name, usage in initial_usage.items()}
    min_free = {name: usage.free for name, usage in initial_usage.items()}
    start = time.monotonic()
    child = subprocess.Popen(args.command)
    while True:
        try:
            status = child.wait(timeout=60)
        except subprocess.TimeoutExpired:
            status = None
        current = collect(args.ninja_log)
        common = [key for key in current if key in reference and statistics.median(current[key]) > 0]
        ratios = [statistics.median(reference[k]) / statistics.median(current[k]) for k in common]
        sample = dict(elapsed_s=round(time.monotonic()-start, 1),
                      completed_sample_outputs=len(current), matched=len(common),
                      median_linux_over_mac=round(statistics.median(ratios), 3) if ratios else None,
                      exit_code=status)
        if args.mode == "resume":
            sample["existing_sample_outputs"] = len(existing)
            sample["new_sample_outputs"] = len(current.keys() - existing)
        if volumes:
            sample["disk"] = {}
            for name, path in volumes.items():
                usage = shutil.disk_usage(path)
                peak_usage[name] = max(peak_usage[name], usage.used)
                min_free[name] = min(min_free[name], usage.free)
                sample["disk"][name] = {
                    "initial_free_bytes": initial_usage[name].free,
                    "free_bytes": usage.free,
                    "min_sampled_free_bytes": min_free[name],
                    "used_bytes": usage.used,
                    "peak_sampled_used_bytes": peak_usage[name],
                }
        print(json.dumps(sample), flush=True)
        if status is not None:
            return status


if __name__ == "__main__":
    raise SystemExit(main())
