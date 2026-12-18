"""Stream Android Ninja's frontend.proto dry run without storing its command log."""
import hashlib
import io
import os
import re
import select
import subprocess
import tempfile
from pathlib import Path

PATHS = re.compile(rb'out/soong/\.intermediates/[A-Za-z0-9_./@+=~-]+')


def _require(condition):
    if not condition:
        raise ValueError('Incomplete or invalid Ninja dry-run event stream')


def _varint(stream):
    value = 0
    for shift in range(0, 64, 7):
        b = stream.read(1)
        _require(b)
        value |= (b[0] & 127) << shift
        if b[0] < 128:
            return value
    raise ValueError('Invalid Ninja varint')


def _message(raw):
    size = len(raw)
    buf = io.BytesIO(raw)
    fields = {}
    while buf.tell() < size:
        number, wire = divmod(_varint(buf), 8)
        _require(number and wire in (0, 2))
        value = _varint(buf)
        if wire == 2:
            data = buf.read(value)
            _require(len(data) == value)
            value = data
        fields.setdefault(number, []).append(value)
    return fields


def _read(stream, details=None, observe=None):
    inputs, outputs, pending = set(), set(), set()
    hashes = []
    total = started = finished = 0
    while stream.peek(1):
        length = _varint(stream)
        payload = stream.read(length)
        _require(len(payload) == length)
        status = _message(payload)
        _require(len(status) == 1 and not finished)
        kind, (body,) = status.popitem()
        event = _message(body)
        if kind == 1:
            total, = event[1]
        elif kind == 2:
            started += 1
        elif kind == 3:
            finished += 1
        elif kind == 4:
            edge, = event[1]
            command, = event[6]
            _require(started and edge not in pending and event[4] and command)
            pending.add(edge)
            if observe:
                observe(event)
            inputs.update(event.get(3, ()))
            inputs.update(PATHS.findall(command))
            outputs.update(event[4])
            digest = hashlib.sha256()
            for number in (3, 4, 6):
                for item in event.get(number, ()):
                    digest.update(bytes([number]) + len(item).to_bytes(8, 'big'))
                    digest.update(item)
            hashes.append(digest.digest())
            if details is not None:
                for name in event[4]:
                    details[name] = (digest.digest(),hashlib.sha256(command).digest())
        elif kind == 5:
            edge, = event[1]
            _require(edge in pending and event[3] == [0] and not any(event.get(15, ())))
            pending.remove(edge)
        else:
            _require(kind == 6)
            if event.get(1, [0])[0] >= 2:
                raise ValueError(event.get(2, [b'Ninja dry run failed'])[0].decode(errors='replace'))
    _require(started == finished == 1 and total == len(hashes) > 0 and not pending and outputs)
    return outputs, inputs, hashlib.sha256(b''.join(sorted(hashes))).hexdigest(), total


def await_frontend(proc, stream, anchor):
    # nsjail closes inherited descriptors before Ninja opens its FIFO.
    # Keep one writer in the parent until Ninja sends data or the launcher exits.
    poller = select.poll()
    poller.register(stream, select.POLLIN)
    while proc.poll() is None and not poller.poll(250):
        pass
    anchor.close()


def plan(command, goals, tmpdir, details=None, observe=None):
    with tempfile.TemporaryDirectory(dir=tmpdir) as folder:
        fifo = Path(folder)/'frontend'
        os.mkfifo(fifo, 0o600)
        with os.fdopen(os.open(fifo, os.O_RDWR), 'wb', buffering=0) as anchor, fifo.open('rb') as stream:
            args = [*command, '-n', '-j1', '-v', '--frontend_file', fifo, *goals]
            with subprocess.Popen(args) as proc:
                try:
                    await_frontend(proc, stream, anchor)
                    result = _read(stream,details,observe)
                except BaseException:
                    proc.kill()
                    raise
                if proc.wait():
                    raise subprocess.CalledProcessError(proc.returncode, args)
                return result
