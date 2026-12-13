# Android Q VNDK 29 graph replay on macOS ARM64

The saved vndk-piex-opt.ninja graph resolves all 248 Soong targets in the payload inventory. The Bash dispatcher dry-run scheduled 340 actions against its existing outputs. Real replay exposed modern Clang warning and native linker issues; the action count changes as build actions and their flags change.

Use the native ld.lld from the Android 17 Darwin toolchain for ELF links. Remove the obsolete -Wno-return-std-move-in-c++11 flag. Keep TMPDIR, TMP and TEMP inside the build volume and use modern Bash for the legacy toc.sh and strip.sh helpers: macOS system Bash still tried to put here-document scratch files on a full system disk.

Replay passed the previous failure points after applying source-scoped warning overrides to libunwind, libbase, libcutils, libprocessgroup, libutils, libhidl and libhwbinder. The replay reached LLVM host support compilation, where unused-but-set-variable and nontrivial-memcall are now being tested as nonfatal diagnostics. These are replay findings; neither clean graph regeneration nor full VNDK recompilation is verified by them.


## Completed diagnostic replay

The final Ninja replay completed 338/338 remaining actions and exited 0 with all 248 Soong targets requested. The Bash packaging scripts used these output paths plus three previously source-built compiler-rt libraries. Signed APEX SHA-256: 03d2ff5a682be16174fdaa846c12305ca10dacee1a4fdfd6048c32eca611f83a. ZIP alignment, AVB signature and payload hashtree verification passed. This was an incremental replay of a locally generated graph, using the diagnostic AVB identity. It does not certify fresh graph generation, a clean build or TEST upgrade compatibility.

## Fresh output graph

Regenerated the Android Q graph in a new output directory from the prepared source tree and the final files-vndk-rs-v12 Blueprint list. The local generator needs the HIDL and LLVM/Clang plugins and must run from a copy inside the output directory. Added two empty legacy VTS defaults strictly for this diagnostic graph. After staging ARM64 hidl-gen, aidl-cpp and sbox, Ninja dry-run accepted all 248 requested Soong outputs. The generator and host tools were already available from earlier source builds, so this does not verify bootstrap from an empty checkout.

## Fresh output compilation

The freshly generated graph built all 248 Soong targets in the new output directory. The final resume completed 2738/2738 actions, exit 0. This run used a workspace-local python alias to Python 3 for the legacy LLNDK generator and selected Clang integrated assembly for libcrypto_no_clang ARM assembly. Packaging these outputs plus the three earlier source-built compiler-rt libraries produced SHA-256 12432e2aa011c7ca8afb08f4db0f65b09cd76461fe6389e9a0849dbc72c05e37; ZIP alignment, AVB signature and payload hashtree verification passed. Build inputs still include the prepared Q source tree and host tools, and the output uses diagnostic signing.

## Empty target output with Python execution denied

On macOS ARM64, Soong generated a new graph, the published Bash and awk transforms rewrote it, and Ninja built all 248 requested targets in 3846 actions with exit code 0. No previously compiled target libraries were copied into the output. The prepared source tree and native Soong, HIDL, AIDL and sbox inputs were reused. Graph generation, Ninja and packaging ran with Python-named executables denied by a macOS sandbox. Embedded interpreters remain unaudited.

Packaging reused three previously source-built ARM compiler-rt libraries, the diagnostic AVB identity and the AOSP test APK certificate. ZIP alignment, AVB signature and filesystem hashtree verification passed. APEX SHA-256: aab7a42cb393b47adc4e0fa726c8f2c34de6247f30c78cf97190afcd516e3efb. Source hydration and host bootstrap from an empty checkout, signing parity with r18, and an end-to-end K518 installation kit remain open.

## Single compile-and-sign entry point

Run compile-r18-vndk29.sh with the prepared Q sources, native Soong generator and host tools, Android 17 packaging tools and ARM compiler-rt output. It generates an isolated Ninja graph, builds the target libraries and signs the APEX with the verified r18 identity. On macOS ARM64, a new target output ran all 3846 actions and produced SHA-256 63e7790a3a4a089d282c5ff59c89a9ae203145e8756dc2b703a3a4594d6e446d. ZIP alignment, AVB hashtree and both signing identities passed. The Q source and host-tool bootstrap are still separate prerequisites. The APEX digest differs from the earlier output, so bitwise build reproducibility has not been established.

## Location of the cross-output APEX differences

Compared all 248 target ELF32 libraries from two independently populated output directories, including section name, flags, size and bytes. Two files matched byte-for-byte. The differing sections in the other 246 were exclusively .note.gnu.build-id and .gnu_debugdata. All other sections, including .text and dynamic linkage sections, matched. The ZIP entry names, uncompressed sizes and timestamps matched, but the ext4 payload and its signature coverage changed. This isolates the observed target differences to build identification and compressed debug metadata. It does not prove which compiler or linker input caused those differences or establish bitwise image reproducibility.

The compile entry point now loads its 462 Blueprint paths and ARMv7 API 29 Soong configuration from the repository. On Darwin ARM64 the checked-in inputs regenerated a graph with 52657 Ninja targets, including all 248 manifest outputs. The run reused the prepared Q sources and native Soong generator.

## Native Soong bootstrap for the K518 VNDK graph

build-q-soong.sh accepts Q_SOURCE as its sixth argument to include the checked-out HIDL, LLVM and Clang plugins. The build archives tracked sources, initializes fresh Go caches inside its work directory and checks Go module downloads through the checksum service. On macOS ARM64 it compiled a new Mach-O ARM64 generator. That binary created a graph containing all 248 K518 VNDK targets using the tracked input list and Soong configuration. The Q source repositories were already present.

fetch-q-soong-sources.sh fetches the seven exact upstream commits into bare shallow repositories. A macOS ARM64 run from an empty directory downloaded all seven repositories, built the generator with fresh Go caches, and verified all 248 required outputs in a fresh graph. Graph generation used the existing prepared Q target source tree. No local source checkout was used as input to the generator compilation.

## Downloaded target source tree compilation

Fetched the 74 target repositories at the manifest revisions, staged local K518 graph files and applied the tracked compatibility changes. The ARM target compilation finished after incremental resumes. The final resume completed 538/538 actions. The resulting signed APEX SHA-256 is 4c0675c15db321f81be3139693105bed959fc8f7cc5c409919b556f20fe02e45. APK alignment, r18 signing identities and AVB hashtree verification passed. This diagnostic reused native host tools, compiler runtimes and Android 17 packaging tools from earlier source builds. Several steps were prepared manually and full clean orchestration remains open.

## Fresh ARM static runtimes

Fetched toolchain/compiler-rt at 339339a0401a5c13211e93775ab9364e5c5aad24 from Android Git and rebuilt the Q ARM builtins, Scudo minimal static archive and UBSan minimal archive on macOS ARM64. Builtins contained 216 ARM archive members and exported __aeabi_uidiv. Scudo contained 59 ARM members. Replacing the three earlier archives in the downloaded Q tree and rerunning the 248 target build completed successfully. Host tools and platform outputs still came from earlier builds.

## Fresh Scudo minimal shared runtime

Compiled the 59 Scudo and sanitizer objects plus new/delete from fetched compiler-rt revision 339339a0401a5c13211e93775ab9364e5c5aad24, then linked with the Q graph CRT, libgcc and generated libc, libdl and liblog stubs. The ARM shared object links with --no-undefined, has the expected SONAME and the same 111 exported symbol names as the prior runtime. SHA-256: 548e91f47c97785fb078462820f500e902eb31bf00028d1d0151c046422b843f. Symbol names alone do not verify ABI or device behavior. The full Scudo and standalone UBSan shared runtimes remain to bootstrap in the clean pipeline.

## Full Scudo source link probe

Compiled the full Scudo coverage, symbolizer and UBSan objects from compiler-rt revision 339339a0401a5c13211e93775ab9364e5c5aad24 with the native ARM64 NDK compiler. The Android ARM shared link completed with --no-undefined against Q graph stubs. Using emulated TLS for the coverage object and the Android GCC emutls implementation recovered all 191 reference export names. The output exports 197 names and has SHA-256 8be248f666151a11960ae40a9943e41744e7ff1188bc29b4fcfdd59e1915785d. This diagnostic link reused an NDK and the GCC archive, and it has not been validated on TEST. Automated source-only bootstrap and ABI verification remain open.

## Standalone UBSan source link probe

Compiled the standalone and C++ UBSan source objects and linked them with fresh sanitizer objects and Q graph stubs for Android ARM. The --no-undefined link succeeded. All 149 reference export names are present in the 159 exported names. The coverage object requires native TLS for the reference __sancov_lowest_stack TLS symbol, unlike the full Scudo probe which used emulated TLS. SHA-256: 4aa8b2f6cdb7ffa4b92ccbbd6381741b58b1da69f8612e9031f90eea0d30432a. This diagnostic reused the NDK and GCC archive. ABI, device behavior and automatic clean bootstrap remain unverified.

## Native HIDL and AIDL host generator rebuild

Built hidl-gen from the fetched Q HIDL revision b741cac04c46e697f8f38d8e0562a2ef9472fa6f and aidl-cpp from Q system/tools/aidl revision 39054a60696b2994efe5788eef5f208736994de0 on macOS ARM64. Both executables passed architecture checks. hidl-gen generated C++ headers for android.hardware.power@1.1::IPower from the fetched Q tree; aidl-cpp generated C++ source and headers for a sample interface. The probe reused prepared Bison, Flex, OpenSSL and compiler inputs. AIDL was archived from a local checkout, so its independent fetch is still to be automated.

## Fresh versioner build

build-q-versioner.sh built a new macOS ARM64 versioner from the fetched Q Bionic and system/core sources using Homebrew LLVM 22. The executable generated ARM API 29 Bionic headers using bionic/libc/versioner-dependencies and produced stdio.h. The LLVM installation was already available; acquisition and clean end-to-end integration remain open.

## Native host generator bundle

build-q-host-tools.sh builds Q hidl-gen, aidl-cpp and sbox together from supplied sources. The macOS ARM64 test built all three; sbox also passed a sandbox output test. The test used the Android 17 Bison 3.8.2 and its matching BISON_PKGDATADIR, plus the existing OpenSSL installation; it does not yet prove acquisition of every dependency by the full build script.

The clean host-tool replay exposed a missing linker on Q partial ARM links. The graph rewrite now adds the native ld.lld to the partial-link rule; the previously failing crtbegin_so link was rerun independently and produced an ARM EABI5 relocatable object. The complete resumed run is still in progress.

The first source-built HIDL generator omitted two necessary Q compatibility patches. The builder now patches temporary EnumType.cpp and generateCpp.cpp before compilation. In a resumed target graph, generated graphics headers contained inline constexpr and Wi-Fi headers contained the guarded NAN undef. The full graph replay remains in progress. Homebrew clang and ld.lld must use matching LLVM versions when LTO bitcode is present; 22.1.8 bitcode was rejected by 22.0.1 LLD.

## Freshly built host generators with downloaded Q targets

A regenerated graph with source-built Soong, HIDL, AIDL and sbox completed all 248 target libraries after correcting the partial-link rule, matching Clang and LLD at 22.1.8, and applying both tracked HIDL generator patches. The final incremental resume completed 3054/3054 actions. Packaging used source-built compiler-rt payloads and existing Android 17 packaging tools. The resulting signed APEX SHA-256 is 64364d595a12293c164d416f9b4b51e208586740834f869f569cf1c10aa986df; certificate identity, AVB footer and SHA-256 hashtree verification passed. This run reused an earlier versioner and staged platform tools, involved manual recovery, and did not verify a clean complete firmware build or device ABI.

compile-r18-vndk29.sh now checks the Q clang and ld.lld release versions before creating an output directory. A negative test rejected Clang 22.1.8 with LLD 22.0.1 before output creation.

Replacing the staged versioner with the separately source-built ARM64 versioner caused a rebuild of 2953 dependent actions; all completed. Repacking the 251-library APEX with the same source-built runtime payload passed identity and hashtree verification and produced the identical SHA-256 64364d595a12293c164d416f9b4b51e208586740834f869f569cf1c10aa986df. This is an incremental replay, not an unattended full firmware build; Android 17 packaging tools and staged inputs were reused.

The host bundle can now be built directly from fetched Q Git repositories by build-q-host-tools-from-bare.sh; extraction is temporary. On macOS ARM64 all three tools built, sbox passed its built-in output test, AIDL generated a sample, and HIDL generated Wi-Fi headers containing both compatibility fixes. The existing independently fetched AIDL repository was linked into the expected bare-fetch layout for this test; the Q tree, Bison data, OpenSSL and Go were reused.

## Combined source-host bootstrap and target build

compile-r18-vndk29-from-q-sources.sh builds Soong, HIDL, AIDL, sbox and versioner, then builds all 248 target libraries and signs the VNDK APEX. On macOS ARM64, a run with a new output directory completed 3846/3846 actions without intervention; the signed APEX SHA-256 was 219b335aee3c92babd118a2b23c853356731ff6ccb3b91f936dd1c120eaa9f56 and AVB hashtree and signing identity checks passed. The graph selects the source-built versioner through K518_Q_VERSIONER without overwriting the Q tree. The run reused the prepared Q source tree, ARM runtimes, Android 17 packaging tools and installed native dependencies. Fetching and preparing those inputs, full firmware assembly, VINTF and device behavior remain unverified in this combined run.

## Native tool staging and compiler-rt retrieval

stage-q-native-tools.sh stages the native Q graph tool paths from a supplied Android 17 tree and LLVM installation, verifies ARM64 executables and refuses to overwrite existing inputs. A clean fixture passed the Bison and binutils probes and the overwrite refusal. fetch-q-compiler-rt.sh retrieved and checked revision 339339a0401a5c13211e93775ab9364e5c5aad24 from Android Git. Using it, build-q-static-runtimes.sh rebuilt the three ARM static archives in a separate fixture from the existing Q Bionic and compiler-rt sources. This still uses installed LLVM and ARM binutils, Android 17 tools, and existing Q source inputs; the Q GCC archive inputs and full end-to-end bootstrap remain unresolved.

## Fresh Q source preparation sequence

prepare-q-vndk29-sources.sh completed all six stages on macOS ARM64 from a new directory on /Volumes/NVMe: it fetched 74 Q target repositories and eight Q host repositories from Android Git, applied the tracked K518 patches, staged native graph tools, fetched compiler-rt and built the three ARM static runtimes. This is a preparatory test: it used the existing Android 17 tool tree and installed LLVM/ARM binutils. The fetched Q graph still includes prebuilt GCC archives; replacing or proving their removal is necessary before claiming a source-only firmware.

The first graph generation from the new Q tree exposed a missing tracked build/fs_config input referenced by a Bionic symlink. The preparation sequence now downloads the specific upstream file and verifies SHA-256; the manually repaired diagnostic tree passed that file check and graph generation is being retried. The file is a graph input and was not executed in this check.

The freshly fetched Q tree subsequently completed 3846/3846 target actions using the freshly built host generators and versioner; the signed APEX SHA-256 was b41ae3ec6da7667f82e8e1e0b9c5c2de7f4408aabe0bc9e71e4482577e1121f4 and AVB hashtree and signing identity checks passed. This required a manual retry after fetching the missing fs_config graph input; the fix is now included in the preparation script but has not yet been rerun from an empty directory. Three shared compiler runtimes and Android 17 packaging tools came from prior builds, and Q GCC prebuilt archives remain in use. This result is not a complete source-only firmware or device validation.

## Diagnostic replacement of Q graph GCC archives

A clean target-output build used the source-built Q compiler-rt builtins archive in place of the graph libgcc input and a deliberately empty diagnostic archive in place of libatomic. The graph contained no remaining references to those two original archive paths. All 3846 actions completed; signed APEX SHA-256 0116f3f3ed2c283f131caf1bdccfdf9a70ea58b11aeca0f593bc9702cffad6f8 passed AVB and signing checks. Against the previous source-tree build, all 248 target ELFs had matching checked headers, SONAME, exports, exported object sizes, imports and DT_NEEDED sets. Ten libraries legitimately had no dynamic exports and were checked with an explicit allow-empty option; default behavior still rejects them. This is a link and symbol screen, not proof of C++ ABI, exception unwinding, atomic semantics or device behavior. The three reused shared compiler runtimes were not rebuilt in this test and their existing GCC dependencies remain open. The alternate archives remain opt-in diagnostic graph inputs, not production defaults.

## Source GCC runtime experiment for Scudo

Fetched a sparse Android GCC 4.9 tree at 7fc85b5c7cbbab59b0dbae07441a2d02f0c527ee. build-q-gcc-runtime-probe.sh compiles the ARM unwinder, personality support, division helpers and weak divide-by-zero handlers, and combines them with source-built compiler-rt builtins. The generated tconfig/tsystem files are experimental and have not been compared with a configured GCC build. The archive linked the Scudo Minimal source objects with --no-undefined. Against the previous runtime, the ELF screen found all 111 reference exports and the same exported object sizes, with 11 extra exports. This is not GCC provenance equivalence, full ABI, exception or device validation. The full Scudo and UBSan shared libraries remain untested with this archive.

A diagnostic linker map localized the 11 additional compiler-rt symbols in Scudo Minimal. A repeat link using K518_SCUDO_LOCAL_MAP and q-scudo-local-probe.map had exactly the same 111 checked dynamic exports and matching DT_NEEDED sets as the earlier runtime. This does not establish binary or behavioral equivalence, correct exception handling or device compatibility; the map remains opt-in for the probe.

## Full Scudo and UBSan source GCC diagnostic

The GCC source probe can optionally build the POSIX emulated-TLS implementation. Three Q runtime libraries linked without the prebuilt libgcc, using source-built GCC and compiler-rt objects and a source-built Q target graph. Export screening with diagnostic keep/local maps matched all reference names and object sizes. Import comparison exposed a behavioral concern: the first probe used the no-op GCC division-by-zero handler and lacked the reference raise import; the script was corrected to compile the Linux SIGFPE handler. After that correction, the three libraries still have differences in imported memcpy/memset versus ARM EABI helper symbols, although checked exports and DT_NEEDED match. The generated GCC target configuration is provisional; source revision equivalence, complete ABI, exception/TLS behavior and device execution remain unverified. These options and maps are diagnostic only.

## Source GCC diagnostic runtimes and image check

build-q-shared-runtimes-probe.sh rebuilt the three Q shared runtimes from the fetched GCC 4.9 and compiler-rt sources and the Q graph output, retaining only payload files on success. Combined with the Q target libraries linked using the source-built archive and an empty diagnostic libatomic, the signed VNDK APEX SHA-256 was 61f0b1dff9450e5fe529c3c129fe4116d93a7a44193a03965401b246a41360c5. Repacking the existing Android 17 boot/system/vendor bases required a fresh overlay-tar built from current repository source; APEX readback matched, 44 APEX packages activated for the offline check, VINTF returned COMPATIBLE, image hashes and protected-range verification passed. This is diagnostic only: GCC target configuration is provisional, imports differ for the shared runtimes, earlier Android 17 base images and host tools were reused, and no device behavior or clean full firmware build was verified.

## One-pass source GCC VNDK diagnostic

build-q-source-vndk-probe.sh was run on macOS ARM64 using the newly fetched prepared Q tree and GCC source checkout. It rebuilt host tools, built all 3846 target actions using source-built compiler-rt instead of the two GCC target archives, built the three shared runtime probes, signed the APEX and checked its AVB hashtree and signing identity. SHA-256: 2f83ee594791c5749591e1771e0e90cf12861d5e9b7cc5ddd2f6ed269729f62d. Its temporary work directory was removed on success, leaving only the APEX. The run reused prepared Android 17 inputs, NDK, LLVM and host packaging tools; GCC configuration and runtime imports remain diagnostic. It does not prove a clean full firmware build or device behavior. A separately built APEX from the same source recipe passed the offline image/VINTF test described above; this exact output was not repacked into system.

## Android 17 LLVM host experiment

The Q versioner compatibility patch now selects the available Clang virtual-file-system API. With Homebrew LLVM 22.1.8, the rebuilt versioner generated ARM API 29 Bionic headers. Android 17 provides native LLVM 22.0.1 headers and libraries; using Apple ld and an explicit runtime search path produced an ARM64 versioner, but a real header-generation run aborted with an invalid-free stack involving the two C++ runtimes. Merely forcing the bundled C++ library did not fix the abort. A separate install-name experiment using system libc++ failed to load due to missing unwind symbols. Therefore the bundled LLVM path remains unverified and is not selected as a replacement for the working Homebrew path.

The bundled Android LLVM versioner failure was isolated to two incompatible libc++ runtimes in one process. build-q-versioner.sh now creates a local shim that reexports the macOS C++ runtime and system unwinder when LLVM depends on its private @rpath libc++. The scripted ARM64 AOSP LLVM 22.0.1 versioner generated ARM API 29 headers byte-identical to the Homebrew LLVM 22.1.8 versioner output. The Homebrew build path was also retested. A complete target graph using only the bundled LLVM remains to be verified; the shim has only this header-generation test.

### Android LLVM without an installed NDK

The Q source probe now takes PREPARED_Q GCC_SOURCE LLVM_PREFIX LLD AOSP
AOSP_HOST_OUT OPENSSL NEW_OUTPUT. The shared runtime probe takes Q_SOURCE
COMPILER_RT GCC_SOURCE LLVM_PREFIX LLD SOONG_OUT NEW_OUTPUT. Pass the
Android clang-r584948b prefix for this reproduction. Full Scudo and UBSan
use the Q libc++, libc++abi and Bionic headers. The minimal build still
uses Xcode clang++.

On Darwin arm64 the resumed Ninja run finished 2834/2834 actions.
The shared runtime probe produced three ARM EABI5 shared objects.
build-r18-vndk29-apex.sh verified the signing identity, AVB metadata
and hash tree. Observed APEX SHA-256 was
32ee982193e06b731e32d6e935624ee406c28df258830a90ccceb64ef477907e.
The run reused prepared sources, host packaging tools and Homebrew LLVM
utility links. It did not exercise a clean bootstrap or device runtime.

### Static runtime tools on Darwin arm64

build-q-static-runtimes.sh prepends its LLVM_BIN argument to PATH.
The builtins and Scudo scripts use llvm-ar, llvm-ranlib, llvm-objdump,
llvm-nm and ld.lld instead of GNU ARM binutils. Standalone callers must
supply these tools on PATH. The target graph uses Bash from PATH.

With Android clang-r584948b/bin, private CMake and Ninja, and macOS
system tools on PATH, the static build resolved __aeabi_uidiv and linked
the whole Scudo archive. Extracting the previous GNU and new LLVM archives
and comparing their directories gave byte-identical object files for all
216 builtins and 59 Scudo members. The archive hashes themselves differ.

### Integration in the candidate build

MacBuild/build-test-vndk29 takes AOSP and NEW_OUTPUT after the platform
build. It fetches Q and GCC sources and selects the single Darwin LLVM
prefix in the kit. The source probe now takes PREPARED_Q GCC_SOURCE
LLVM_PREFIX LLD AOSP AOSP_HOST_OUT NEW_OUTPUT. The root script passes
the output to pack-test-kit for comparison with the EROFS payload.

The Darwin arm64 target replay used a fresh output directory, prepared Q
sources, existing host generators, newly archived builtins and previously
built shared runtimes. All 3846 Ninja actions completed with system Bash
and Android LLVM tools. AVB metadata and hash tree verified for APEX
317479b515244078e10961f9909515364624828855ab363d49f9c7e9861c855b.

Separately rebuilt hidl-gen, aidl-cpp and sbox from bare repositories.
The CommonCrypto generator linked only libSystem and libc++ and matched
the prior generator's hash output for android.hardware.power@1.0 types
and IPower. The combined root build still needs a clean run.

### Offline repack of the Android LLVM target replay

The APEX with SHA-256 317479b515244078e10961f9909515364624828855ab363d49f9c7e9861c855b
was packaged using the current overlay-tar source and existing MNG r18
platform, boot and vendor outputs. The extracted EROFS APEX matched byte
for byte. The native C11 path activated 44 packages and checkvintf
reported COMPATIBLE. The offline k518-restore --check returned zero for
all 13 entries. This run predates the two extra provenance reports.
It did not test a clean platform rebuild or boot the device.

Image SHA-256 values and checked ranges:

```text
d07ad9e3f167dcd4f3fddd4bf68945f8b71cfc039ff601720f980e8cb5b9018b  images/boot.img
31364022c5c00f7930cdb01c10bdb19e6256b621ec46dff9fa5f6685da7d39e0  images/resource.img
b6beea775d878747cd99e900ec0df5ef73e638fe1c8086beb5a8e535f402dc98  images/system.img
63f8751cfd48df409aea136a729f50e57e3b0f5fd854dc6ce1f1ab1957237d91  images/vendor1-prefix.img
system.img 973078528 / 973078528 bytes, Loader LBA [737280, 2637824), Linux LBA [745472, 2646016)
vendor1-prefix.img 234881024 / 234881024 bytes, Loader LBA [5554176, 6012928), Linux LBA [5562368, 6021120)
Protected Linux LBA ranges /data [2646016, 4939776), factory userdata [6041600, 30535680)
Verified MNG installer c16db4e2af34b27afdffe38fe3bea816c13ba2d2 4c996446cca37bd4174c1654f226015b00d838f471f86bd79c3bdf8f511b89d5
```

### Sparse NDK inputs

Removing the NDK Blueprint entirely breaks Soong resolution for SDK
variants such as libnativehelper_compat_libc++. The K518 targets do not
consume those variants. Fetch only the Blueprint files, current symlink,
Android support sources and required C++ headers. Preserve the ARM
directory layout from Git tree metadata for Soong path validation.

For 7602a59fae84a55e87f3b616c4730b643ea70690, git count-objects -vH
reported 1.23 MiB packed instead of 110.58 MiB. The network checkout
matched the reduced test tree (excluding .git, checking current separately).
Soong generated the graph with that tree. Ninja -t inputs for the 248
selected libraries listed 10504 inputs before rewriting, none under
prebuilts/ndk. This is a graph check, not a clean firmware build.

### K518 MNG r18 — native VNDK retry on macOS

The fresh a7ac062 checkout completed 3846/3846 target actions using a
previously prepared Android 17 platform and host tools. With Homebrew
excluded from PATH, the runtime step then failed on arm-none-eabi-as.
Clang's integrated assembler rejects the GCC macro promoting both weak
division handlers to global. Remove that directive inside ARM_FUNC_START
only in the generated division assembly and check both weak symbols with
llvm-nm. The next failure was expansion of empty tls under /bin/bash with
nounset. Guard both optional flags arrays for Bash 3.2.

Replaying build-q-shared-runtimes-probe.sh and build-r18-vndk29-apex.sh
against those target outputs passed AVB, hashtree and signing identity
checks. Result SHA-256 448b0fb6d4c0fe92b8f2ccd49122919c6591bb2f30f5c8840e8b7a0176acbc0a.
This was a resumed build. The new host-tool order in 5e6aca6 still needs
a fresh integrated build and VINTF verification with the new package.

### Explicit targets under the macOS workspace sandbox

A standalone clean start at 73d633c completed stages 1–6 including APEX
host tools. Stage 7 reported a denied here-document temporary file at
build-vndk29-targets.sh, followed by a missing vtsc dependency for a VTS
driver. Bash had left the target array empty, so Ninja walked the default
graph. Split validated paths on newlines with globbing disabled and
require exactly 248 before executing Ninja. A sandboxed dry run at the
same directory depth selected 3846 actions without vtsc. Three additional
runtime libraries are built outside this Ninja graph.
