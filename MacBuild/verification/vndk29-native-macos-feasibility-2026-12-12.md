# VNDK v29 source-build feasibility on Apple Silicon — 2026-12-12

## Finding

The clean native K518 Android 17 build completed, but its source-input audit rejects the board's `com.android.vndk.v29.apex` prebuilt. This note records why it has not yet been replaced by a source-built snapshot.

AOSP documents that a VNDK snapshot is generated from the matching Android release source tree. Its documented target is `vndk`; the corresponding source-tree command is `lunch aosp_<arch>-user && m -j vndk dist`. This is a build procedure, not evidence that an arbitrary newer VNDK or a different branch is ABI-equivalent to the K518 snapshot. [AOSP: Generate VNDK snapshots](https://source.android.com/docs/core/architecture/vndk/snapshot-generate)

The VNDK 29 snapshot metadata identifies build 9076754 from `qt-gsi-release`. The primary AOSP commit that updated the v29 snapshot records both the build number and source branch; the Android 12 GSI branch contains that same 9076754 snapshot as prebuilts. These are binary snapshot records, not the original source tree. The public `platform/manifest` request for `qt-gsi-release/default.xml` returned HTTP 404 on 2026-12-12. Its exact source manifest and project revisions are therefore unavailable from the checked public location. Do not silently substitute another branch. [AOSP snapshot update](https://android.googlesource.com/platform/prebuilts/vndk/v29/+/967b2640b2df8ce5e95ac53e5646bd9cee9ae327) · [Android 12 GSI snapshot](https://android.googlesource.com/platform/prebuilts/vndk/v29/+/refs/heads/android12-gsi)

The nearest public candidate is the immutable `android10-gsi` manifest at commit `e2d64991279f3accff110dbce234acf70a921918`. Its decoded SHA-256 is `2532c2c1709b291f59053ef3592850978a92c9baaa8f45fadca45d0dc7f0829e`. It is not the missing `qt-gsi-release` manifest and does not prove that its output matches build 9076754.

The candidate branch's `build/core/envsetup.mk` identifies `HOST_ARCH` only when `uname` contains `x86_64` or x86; its host prebuilt layout is `darwin-x86`. The corresponding public project manifest includes Darwin x86 host toolchains. On an ARM64 Mac, this source build is not natively supported by that branch as-is. Using those Intel tools would require Rosetta, which is outside the native-only build requirement. [android10-gsi manifest](https://android.googlesource.com/platform/manifest/+/e2d64991279f3accff110dbce234acf70a921918/default.xml) · [android10-gsi build host setup](https://android.googlesource.com/platform/build/+/refs/heads/android10-gsi/core/envsetup.mk)

## Next verifiable path

1. Obtain the exact `qt-gsi-release` source manifest/revisions from an authoritative public source, or document that only the public `android10-gsi` candidate is available.
2. If using the candidate, port the Android 10 build host tools to native Darwin ARM64 without Rosetta and prove the `vndk dist` target completes.
3. Compare every generated ARM and ARM64 library, module-path/config file, linker namespace file, and VNDK CIL/APEX payload against the accepted K518 VNDK 29 input. Record symbol/ABI and hash results. A matching filename or a successful Android 17 build is insufficient.
4. Only after provenance, ABI, and policy checks pass, replace the prebuilt input and rebuild system/vendor1 from the clean native script.

## Current build disposition

The 2026-12-12 build remains diagnostic/TEST-ONLY. Its system and vendor1 were built successfully and offline VINTF returned `COMPATIBLE`, but the source-only audit and strict MNG SELinux checks remain open. No image was flashed. See [the build report](../benchmarks/native-k518-build-candidate-2026-12-12.md).

## Follow-up ref audit — 2026-12-12

A direct read-only `git ls-remote --heads https://android.googlesource.com/platform/manifest` confirmed that the public manifest currently advertises no `qt-gsi-release` head. The related public heads resolve to:

| Manifest branch | Commit |
| --- | --- |
| `android10-gsi` | `e2d64991279f3accff110dbce234acf70a921918` |
| `android10-qpr3-release` | `a3b2879c7da9d1e60b35af9688b82fd258e4f267` |
| `android10-release` | `1c222b02bde285fe1272b4440584750154d3882d` |

These refs are possible investigation inputs only; this check does not establish that any one reproduces the v29 snapshot's build 9076754. The strict release gate therefore remains closed until one candidate is built and its complete VNDK payload, configuration, policy, and ABI are compared against the accepted snapshot.

The same audit fetched `build/core/envsetup.mk` from all three public refs above without modifying a source tree. In `android10-gsi`, host architecture selection explicitly recognizes `x86_64` and rejects 32-bit x86; it has no arm64/Darwin-arm64 case, so `HOST_ARCH` remains unset on this Mac. The `android10-qpr3-release` and `android10-release` files show the same legacy host-selection structure in the inspected region. This confirms that compiling VNDK v29 from one of those trees is not an immediate native build; the historical build host must be ported or an exact source manifest/build environment supplied.


## Supplemental manifest ref check — 2026-12-12

A read-only query of both manifest heads and tags, `git ls-remote --heads --tags https://android.googlesource.com/platform/manifest`, returned no ref matching `qt-gsi`, `qt_gsi`, `9076754`, or `gsi.release`. This extends the earlier head-only check: no publicly advertised branch or tag with those names was found. It does not prove that no archived commit or private mirror exists. A build from another manifest still needs explicit provenance and full output comparison before replacing the accepted snapshot.

## Native Blueprint bootstrap probe

From a fresh clone of `platform/build/blueprint` at `e3db6073ea2d6db3b08b74030faefc0a3f5e65e1` (`android10-gsi`), Go 1.27.5 darwin/arm64 compiled `./bootstrap/minibp` with `CGO_ENABLED=0`, `GOTOOLCHAIN=local` and `GOPROXY=off`. The default binary panicked in `blueprint.checkCalledFromInit()` during startup. Disabling inlining only for the root Blueprint package still failed. The following command from the Blueprint root produced a Mach-O arm64 executable whose help command exited successfully on Apple Silicon:

```sh
go build -gcflags='github.com/google/blueprint/...=-l' -o ../minibp ./bootstrap/minibp
../minibp -h
```

This probe reused the native Go compiler from a previous workspace. Clean provisioning, Soong graph generation and VNDK compilation remain to be verified.

## Repeated bootstrap and Soong executable

Ninja 1.13.2 writes a v7 log. Applying [the native Blueprint patch](../experimental/vndk29/blueprint-native-bootstrap.patch) allowed two consecutive minibp generations in the same populated output directory, followed by building and running bpfmt. The second Ninja invocation reported no work.

The android10-gsi Soong checkout at `2f1a080157c2bb0fa945ed947bdec127bb02bdf5` and AOSP golang-protobuf at `e5f96040f99593a411ae059fd3862434ae07e5a6` compiled with the Blueprint checkout above as siblings named soong, protobuf and blueprint. In the soong directory with Go 1.27.5 darwin/arm64 and CGO_ENABLED=0:

```sh
cp go.mod native.mod
go mod edit -modfile=native.mod -replace=github.com/golang/protobuf@v0.0.0=../protobuf
go build -mod=mod -modfile=native.mod -gcflags='github.com/google/blueprint/...=-l' -o ../bin/soong_build ./cmd/soong_build
../bin/soong_build -h
```

The executable is Mach-O arm64 and its help command exited zero. Product module registration through generated plugin imports and VNDK graph generation still need verification.

## Android 10 Soong plugin registration on arm64

For the Soong revision above, generated blank Go imports in cmd/soong_build for all nine packages in its top-level Android.bp with pluginFor: ["soong_build"]: cc, genrule, phony, java, python, tradefed, xml, apex and sysprop (all under android/soong). With only Blueprint inlining disabled, cc/config.init.0 triggered the legacy Blueprint stack-inspection panic. Rebuilding the host executable with `go build -modfile=native.mod -gcflags='all=-l' -o ../bin/soong_build_plugins ./cmd/soong_build` produced a Darwin arm64 executable and help exited zero. No Python interpreter was invoked by this probe.

Ran that executable on a one-source cc_library_shared with vendor_available and vndk.enabled set. Soong recognized the module and reached dependency resolution. Its default fixture selected AArch64 and reported missing compiler builtins, libatomic, libgcc_stripped, libc++, libc, libm, libdl, crtbegin_so and crtend_so. The fixture lacks product inputs. K518 still needs explicit ARMv7 product configuration and the matching AOSP module definitions before a VNDK graph and actual libraries can be verified.

## ARMv7 target and first Bionic objects

Setting DeviceArch=arm, DeviceArchVariant=armv7-a-neon, DeviceCpuVariant=generic, SDK/VNDK=29 and removing the secondary architecture switched the Soong fixture to libclang_rt.builtins-arm-android and libunwind_llvm. This Soong revision rejects cortex-a17 as a product CPU variant. The graph still requires actual Bionic, libc++, compiler runtime, and CRT module definitions.

Fetched android10-gsi Bionic at 97d681690cf9f5f8ffd2cc121716be7f6a08d77a and libcxx at 0f4aeb2943403014a7ef0b949ef2280dba573799. Apple Clang 21 on arm64 compiled Bionic's libc/arch-common/bionic/crtbegin_so.c with -target armv7a-linux-androideabi29 -march=armv7-a -mfpu=neon -fPIC -ffreestanding and include paths libc/include, libc/kernel/uapi/asm-arm and libc/kernel/uapi under Bionic. The sibling crtend_so.S also compiled (using -mcpu=cortex-a17). Both objects are ELF32 ARM EABI5. nm confirmed __dso_handle, atexit and pthread_atfork in crtbegin_so.o. These direct compiler probes do not yet include all flags and inputs of the Soong CRT modules or establish VNDK ABI parity.

## Resolving the ARMv7 runtime graph

Included original Android.bp files for Bionic libc, async_safe, scudo, system_properties, malloc_debug, malloc_hooks, libdl, libm and libcxx. Soong's top-level Android.bp supplies linux_bionic_supported and its dexpreopt/Android.bp supplies soong-dexpreopt. Removing the default HostSecondaryArch=x86 resolved the Darwin x86 variant lookup failure in this probe. HostArch is still x86_64 in the fixture, although the Soong executable runs on ARM64. Native host actions remain to be ported.

Adding the root Android.bp from libcxxabi (b599c4d59ebf8d589c82a1d5fd98a6c0a955fe7b), libunwind_llvm (c84e52d2279c3ba0017511b64515ea56c18e327d) and compiler-rt (aa9a1d65f4e4a4061b666effbc8b7225c1eab7d4) resolved libc++abi and libunwind_llvm module lookup. The next reported undefined names included libclang_rt.builtins-arm-android, libclang_rt.scudo_minimal-arm-android.static, libbase, liblog, libdemangle and test dependencies. compiler-rt's root file declares libcompiler_rt and libcompiler_rt-extras rather than the two required Clang module names. No missing dependency was ignored. This is a partial graph, with zero runtime libraries built in this probe.
