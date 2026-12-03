"""Run on the build host with a C compiler and SQLite development headers."""
import os
from pathlib import Path
import signal
import sqlite3
import subprocess
import tempfile
import time

src = Path(__file__).resolve().parents[1] / 'bootlog.c'
with tempfile.TemporaryDirectory() as name:
    work = Path(name)
    db = work / 'journal'
    boot = work / 'boot'
    reader = work / 'logcat'
    writer = work / 'writer'
    reader.write_text("""#!/usr/bin/env python3
import os, sys
start = sys.argv[2] if sys.argv[1:2] == ['-T'] else '0'
print('--------- beginning of main')
for n in range(1, int(os.environ['END']) + 1):
    stamp = '1796277934.%09d' % (n // 3)
    if stamp >= start:
        print('         %s  735  735 I Example : row %d' % (stamp, n))
""")
    reader.chmod(0o755)
    subprocess.run(['cc', '-std=c11', '-D_POSIX_C_SOURCE=200809L', '-Wall', '-Wextra',
                    '-Werror', f'-DLOGCAT="{reader}"', f'-DDATABASE="{db}"',
                    f'-DBOOT_ID="{boot}"', str(src), '-lsqlite3', '-o', writer], check=True)

    def run(end):
        subprocess.run([writer], env={**os.environ, 'END': str(end)}, check=True)

    def contents():
        with sqlite3.connect(f'file:{db}?mode=ro', uri=True) as conn:
            return [(b, int(line.rsplit(' ', 1)[1])) for b, line in
                    conn.execute('select boot,line from lines order by seq')]

    boot.write_text('boot-A\n')
    for count in (9999, 10000, 10001, 20345):
        run(count)
        assert contents() == [('boot-A', n) for n in range(max(1, count - 9999), count + 1)]
    run(20345)
    assert len(contents()) == 10000 and contents()[-1] == ('boot-A', 20345)
    boot.write_text('boot-B\n')
    run(2)
    assert contents() == [('boot-A', n) for n in range(10348, 20346)] + [
        ('boot-B', 1), ('boot-B', 2)]

    # A quiet live source must flush the last line even while logcat stays open.
    reader.write_text(reader.read_text() + "\nimport time\nsys.stdout.flush()\ntime.sleep(30)\n")
    proc = subprocess.Popen([writer], env={**os.environ, 'END': '3'}, start_new_session=True)
    try:
        until = time.monotonic() + 5
        while contents()[-1] != ('boot-B', 3) and time.monotonic() < until:
            time.sleep(.05)
        assert proc.poll() is None and contents()[-1] == ('boot-B', 3)
    finally:
        os.killpg(proc.pid, signal.SIGKILL)
        proc.wait()
    with sqlite3.connect(db) as conn:
        assert conn.execute('pragma integrity_check').fetchone() == ('ok',)
    assert len(contents()) == 10000
print('PASS: boundary, two wraps, inclusive cursor, new boot, live read and hard stop')
