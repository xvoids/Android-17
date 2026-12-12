# Native ARM division exports in VNDK 29

Relinked the existing source-built ARMv7 objects using their Ninja linker commands and appended -Wl,-u,__aeabi_uidivmod and -Wl,-u,__udivmodsi4. Outputs and checks were kept separate from the original build.

- `libdiskconfig.so` — 0 missing exports, 0 additional exports, 0 missing object sizes.
- `libnl.so` — 0 missing exports, 0 additional exports, 0 missing object sizes.
- `libpng.so` — 0 missing exports, 0 additional exports, 0 missing object sizes.
- `libkeymaster_portable.so` — 0 missing exports, 3 additional exports, 0 missing object sizes.
- `libsoftkeymasterdevice.so` — 0 missing exports, 0 additional exports, 0 missing object sizes.
- `libpiex.so` — 2 missing exports, 3 additional exports, 0 missing object sizes.

These relinks do not yet change the production graph.
