"""Read-only eMMC preflight and full K518 USB transfer into recovery tmpfs."""
import hashlib
from pathlib import Path
import subprocess
import sys
import tempfile
from k518_stream import CHUNK, COUNT, SIZE

def shell(script):
    return subprocess.check_output(['adb', '-d', 'shell', script], timeout=120).decode().strip()

def transfer(image, expected):
    if image.stat().st_size != SIZE or not image.is_file():
        raise ValueError('Expected regular 928 MiB image')
    with image.open('rb') as f:
        if hashlib.file_digest(f, 'sha256').hexdigest() != expected:
            raise ValueError('Unexpected local system digest')
    if subprocess.check_output(['adb', '-d', 'get-state']).strip() != b'recovery':
        raise RuntimeError('Expected USB recovery')
    geometry = shell('cat /sys/class/block/mmcblk1/size /sys/class/block/mmcblk1p11/start /sys/class/block/mmcblk1p11/size')
    link = shell('/sbin/busybox readlink -f /dev/block/platform/ff0f0000.dwmmc/by-name/system')
    if geometry.split() != ['30535680', '745472', '4194304'] or link != '/dev/block/mmcblk1p11':
        raise RuntimeError('Unexpected recovery layout')
    if 'tmpfs /tmp tmpfs ' not in shell('cat /proc/mounts'):
        raise RuntimeError('Expected tmpfs')
    remote = '/tmp/k518-transfer'
    if shell('/sbin/busybox mkdir ' + remote + ' && echo created') != 'created':
        raise RuntimeError('Temporary directory unavailable')
    handed_off = False
    try:
        with tempfile.TemporaryDirectory(dir='.') as folder, image.open('rb') as f:
            piece = Path(folder) / 'piece'
            for i in range(COUNT):
                data = f.read(CHUNK)
                piece.write_bytes(data)
                subprocess.run(['adb','-d','push',str(piece),remote+'/piece'],
                               check=True, stdout=subprocess.DEVNULL, stderr=subprocess.PIPE,timeout=60)
                digest = hashlib.sha256(data).hexdigest()
                result = shell(f'cd {remote} && /sbin/busybox sha256sum piece')
                if result.split()[0] != digest:
                    raise RuntimeError(f'Bad piece {i}')
                shell(f'cd {remote} && /sbin/busybox cat piece >> image && /sbin/busybox rm piece')
                if i % 16 == 15:
                    print(i+1, COUNT, flush=True)
        result = shell('/sbin/busybox sha256sum ' + remote + '/image')
        if result.split()[0] != expected:
            raise RuntimeError('Recovery digest mismatch')
        print(result, flush=True)
        # Recovery owns the tmpfs image once signalled. It can reboot before
        # ADB returns, and deleting the payload during verification races it.
        handed_off = True
        shell('echo done > /tmp/k518-transfer/complete')
        import time
        deadline = time.monotonic() + 600
        while time.monotonic() < deadline:
            status = shell('cat /cache/recovery/k518-check')
            if status == 'PASS ' + expected:
                break
            if status.startswith('RETRY '):
                raise RuntimeError('Recovery write retry: ' + status)
            if status not in ('READY', 'WRITING ' + expected):
                raise RuntimeError('Unexpected recovery status: ' + status)
            time.sleep(2)
        else:
            raise TimeoutError('Recovery did not complete verification')
        if status != 'PASS ' + expected:
            raise RuntimeError(status)
        print(status)
    finally:
        if not handed_off:
            shell(f'/sbin/busybox rm -f {remote}/complete {remote}/piece {remote}/image && /sbin/busybox rmdir {remote}')

if __name__ == '__main__':
    transfer(Path(sys.argv[1]), sys.argv[2])
