# Native ARMv7 libbcinfo on macOS

- `external-llvm` at `da63229963f9c9f0ae304e25b2d7626804692137`
- `external-clang` at `15de91adf9620bdd48369ef8bb90ade214ba187c`
- `frameworks-compile-libbcc` at `78e5aef39ce986608678a2da0c645bd890d92e07`
- `frameworks-compile-slang` at `89b30eb1a1752e98c40eb5a1e4855c2f5a11d252`

The source-only diagnostic used the upstream LLVM and Clang TableGen plugins
imported into the macOS ARM64 Soong binary. Build Soong with
`-gcflags=all=-l` for the legacy Blueprint init stack check. The Clang
version generator was ported to Python 3, LLVM's private regular-expression
sentinel was renamed to avoid the libc INFINITY macro, and libbcc's private
Assert.h was renamed to avoid shadowing the C header on case-insensitive APFS.
The diagnostic graph selects the Android vendor libbcinfo variant and omits the
macOS bcinfo command and shared library. LLVM and Clang TableGen run on macOS.

The ARMv7 output matched the MNG r18 VNDK 29 reference ELF identity, SONAME,
all 26 dynamic exports and the DT_NEEDED set. No extra exports were found.
Final image integration and execution on TEST remain unverified.
