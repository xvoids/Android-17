# Q HIDL ARMv7 linker retention probe

Using the native macOS ARM64 build of Android Q for the MNG r18 K518 reference, relink the existing vendor ARMv7 target from the Soong Ninja graph. Reuse its explicit inputs and dependency libraries. Add these six flags to the original linker command:

    -Wl,-u,__aeabi_memclr -Wl,-u,__aeabi_memclr4 -Wl,-u,__aeabi_memclr8
    -Wl,-u,__aeabi_memset -Wl,-u,__aeabi_memset4 -Wl,-u,__aeabi_memset8

| Library | Reference exports | Missing before | Missing after | Additional after | Missing object name/size pairs after |
|---|---:|---:|---:|---:|---:|
| android.hidl.memory@1.0.so | 171 | 6 | 0 | 1 | 0 |
| libbinderthreadstate.so | 24 | 7 | 1 | 1 | 0 |

Compare against lib/ in the MNG r18 com.android.vndk.v29 APEX. The memory library passes the ELF-header, SONAME and reference-export screen. Binder thread state still lacks the weak libc++ deque clear instantiation shown below. This is diagnostic relinking. Integrate the flags at the relevant Soong targets before running a clean build. Full ABI, on-device behavior and final images are unverified.

android.hidl.memory@1.0.so additional-exports

    _ZN7android2spINS_4hidl6memory4V1_07IMemoryEEaSEOS5_ FUNC WEAK DEFAULT

libbinderthreadstate.so missing-exports

    _ZNSt3__112__deque_baseIN7android18IPCThreadStateBase9CallStateENS_9allocatorIS3_EEE5clearEv FUNC WEAK DEFAULT

libbinderthreadstate.so additional-exports

    _ZNSt3__112__deque_baseIN7android18IPCThreadStateBase9CallStateENS_9allocatorIS3_EEED2Ev FUNC WEAK DEFAULT

