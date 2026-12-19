"""Small Soong and Make inputs absent from the reference compiler path list."""
from pathlib import PurePosixPath
import gzip
import hashlib

# Handled separately by bootstrap, platform-host or the Linux tool snapshot.
EXCLUDE = ('build/soong/', 'build/blueprint/', 'build/make/', 'build/release/',
           'prebuilts/go/', 'prebuilts/build-tools/', 'prebuilts/clang/host/linux-x86/',
           'prebuilts/rust-toolchain/linux-x86/', 'prebuilts/jdk/jdk21/linux-x86/',
           'prebuilts/gcc/linux-x86/host/x86_64-linux-glibc2.17-4.8/')
NAMES = {'go.mod', 'go.sum', 'go.work', 'go.work.sum', '.hash', 'current.txt',
         'removed.txt', 'AndroidManifest.xml', 'AndroidTest.xml', 'apex_manifest.json',
         'compatibility_matrix.xml', 'manifest.xml', 'METADATA', 'LICENSE', 'NOTICE',
         'TEST_MAPPING', 'BUILD.bazel'}
EXT = ('.bp', '.mk', '.go', '.aidl', '.hal', '.aconfig', '.sysprop', '.logtags',
       '.scl', '.rc', '.te', '.xsd', '.fbs', '.flags', '.asciipb', '.proto',
       '.textproto', '.bzl', '.properties', '.cfg', '.conf', '.toml')


def selection(inventory):
    paths = set()
    with gzip.open(inventory,'rt') as stream:
        for line in stream:
            kind, _, name = line.rstrip('\n').split('\t')
            if kind == 'symlink' and not name.endswith(('.mk','.bp','.go')):
                continue
            if name in ('Android.bp','build/CleanSpec.mk') or name.startswith(EXCLUDE):
                continue
            if (name.endswith(EXT) or name.rpartition('/')[2] in NAMES or
                    name.startswith('system/libvintf/libaidlvintf_test_helper/')):
                if (name in paths or any(part in ('','.','..','.git') for part in name.split('/'))
                        or PurePosixPath(name).is_absolute() or '\\' in name):
                    raise ValueError('Unsafe or duplicate build input '+name)
                paths.add(name)
    return paths


def digest(paths):
    return hashlib.sha256(''.join(p+'\n' for p in sorted(paths)).encode()).hexdigest()


def checked_selection(inventory):
    paths = selection(inventory)
    if digest(paths) != '2e40f1fb7cdd6d7da38e2cefcdbcbd40895bc5cde902975079df7bd0aeba3dcc':
        raise ValueError('Unexpected TEST module selection')
    return paths
