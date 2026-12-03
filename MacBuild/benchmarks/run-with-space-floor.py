#!/usr/bin/env python3
"""Run a build while reserving free space on the physical host filesystem."""

import argparse
from contextlib import suppress
import os
from pathlib import Path
import shutil
import signal
import subprocess


def interrupt(child):
    with suppress(ProcessLookupError):
        os.killpg(child.pid, signal.SIGINT)
    child.wait()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--minimum-bytes", type=int, default=5 * 1024**3)
    parser.add_argument("volume", type=Path)
    parser.add_argument("log", type=Path)
    parser.add_argument("command", nargs=argparse.REMAINDER)
    args = parser.parse_args()
    if args.minimum_bytes < 0:
        parser.error("--minimum-bytes must be nonnegative")
    if not args.command:
        parser.error("a build command is required")

    def below_floor(stream):
        free = shutil.disk_usage(args.volume).free
        if free >= args.minimum_bytes:
            return False
        print(f"\nBuild paused: {free} bytes free on {args.volume}, "
              f"floor {args.minimum_bytes} bytes", file=stream, flush=True)
        return True

    with args.log.open("w") as stream:
        if below_floor(stream):
            return 75
        child = subprocess.Popen(args.command, stdout=stream, stderr=subprocess.STDOUT,
                                 start_new_session=True)
        try:
            while True:
                try:
                    code = child.wait(timeout=5)
                except subprocess.TimeoutExpired:
                    if below_floor(stream):
                        interrupt(child)
                        return 75
                else:
                    return code if code >= 0 else 128 - code
        except KeyboardInterrupt:
            interrupt(child)
            return 130
        except OSError:
            interrupt(child)
            raise


if __name__ == "__main__":
    raise SystemExit(main())
