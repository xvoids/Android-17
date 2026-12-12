# RK3288 camera source baseline

MNG r18 registers HIDL 2.4 external/0 and legacy/0 providers. Android 17 retains both provider service targets. The legacy provider requires camera.rk30board.so, which in the reference image depends on librkisp, libjpeghwenc, libvpu, librga, libsync_vendor and the Android camera/UI libraries. Building the provider services alone cannot replace the Rockchip camera module.

Source candidates inspected on GitHub:

- TinkerBoard-Android/rockchip-android-rk-hardware-rk29-camera at 527504611218751e6cd06e00ea92ff6665f5f6f9 (n-mr1-rk3288-tb).
- TinkerBoard-Android/rockchip-android-hardware-rk29-camera_engine_rkisp at a0963760c31baa33e1fb0fffbce4d123d8e901a5 (android10-rk3399).
- TinkerBoard-Android/rockchip-android-hardware-rk29-camera_v3 at 51ec22a8dfde453dfb92bdef1cff9937fd0fce19 (android10-rk3399).

The camera_v3 source at 51ec22a8dfde453dfb92bdef1cff9937fd0fce19 declares the reference module dependencies, including the conditional nativewindow and sync_vendor libraries. Its etc/camera/camera3_profiles_rk3288.xml byte-matches the profile in the r18 vendor image, SHA-256 a75d2dcb423a8a0c0ce9ff7141fb7d5931f4e897633359eaa96f068819780b80. This identifies a closer source baseline than the older RK3288 CameraHal tree. The complete library build and sensor tuning files still need verification.

Compared all 68 reference camera XML paths. 65 were byte-identical to camera_v3 at the pinned revision. The rk3399 profile differs, and the active camera3_profiles.xml is absent by that name upstream but is byte-identical to the source rk3288 profile. The remaining absent input is rkisp1/imx214_YG9626-S600Y7-C_LG-50013A7.xml. The r18 active profile can therefore be staged directly from the pinned RK3288 source, while the IMX214 tuning still needs provenance and applicability checks.

The missing imx214_YG9626-S600Y7-C_LG-50013A7.xml is SHA-256 fa464043333843d28462e87e6bd03d2a3901b586abf501561931f2d6d2779e6a. The selected ISP tree and camera_v3 Android 11, 12 and 14 branch tips do not contain the exact file path. The older RK3288 CameraHal tree has several IMX214/50013A7 calibration files, but no content match even after normalizing line endings. There is no evidence that one can substitute for the r18 tuning.

Native Darwin Ninja completed all 90 actions for both AOSP 2.4 provider services. Both installed in the vendor staging tree as ARM EABI5 ELF executables with their init files. SHA-256: legacy 5e7628687a7a9ae834e96404390550de66ee01cca7e4f2e71026ee3f53f6a4ae, external 97ad3b04c0cc4bb60140c896786804a12def862437c23117bffbf43c9e3ed743. This verifies the provider binaries only; the Rockchip sensor HAL and tuning remain separate.

The a0963760 Rockchip ISP tree builds librkisp from its interface, static ISP engine, analysis and control-loop sources. Its Android targets use three binary ISP plugins (AEC, AWB, AF). The reference vendor ships all three. Every upstream ARM32 plugin has the same ELF Build ID and byte-identical .text as its corresponding r18 file, though the full file differs. This supports provenance for the necessary Rockchip binary exceptions and identifies the repo paths plugins/3a/rkiq/{aec,awb,af}/lib32. The source-built main librkisp and compatibility of the plugin data and relocations remain to verify.

Follow-up ELF comparison verified that all 22 SHF_ALLOC sections in each of the AEC, AWB and AF plugins match r18 in section type, length and contents, including dynamic linkage and relocation data. PT_LOAD mapping parameters match. Differences in the mapped bytes are limited to the ELF header fields for section table offset, count and string-table index. This substantially narrows the full-file differences to section table/debug packaging; device behavior remains outside the static comparison.

A Darwin Clang ARMv7 compiler probe produced objects for mediactl.c, rkcamera_vendor_tags.cpp and CameraWindow.cpp. Current CameraMetadata.h comes from hardware/interfaces/camera/common/default/include. The remaining three interface sources require RKISP=1 and vendor media UAPI headers, then hit a collision: the vendored linux/compiler.h defines __release(x), which expands libc++ tree node-handle calls. Isolate that old annotation macro from C++ headers before linking the full ISP graph.

After guarding the old __release(x) macro in C++, adding the RKISP media headers, ia-engine include and AOSP tinyxml2 path, all six public interface units compiled for ARMv7. Native Clang also built all nine units of the ebase, oslayer and logging dependencies. llvm-ar rcsT produced thin libisp_ebase.a, libisp_oslayer.a and libisp_log.a with 100, 45 and 4 symbol entries respectively. These are build-tree archives; the remaining analyzer, control-loop, ISP engine, calibration and algorithms still need to link into librkisp.so.

Darwin Clang also compiled all nine source units for the calibration database, XML parser, ADPF, AWDR and IA engine. The IA engine requires its own include directory because cam_ia10_engine_isp_modules.h uses an angle include for the adjacent cameric.h. Together with the previous ebase, oslayer and logging results, 18 static dependency objects are now available. The control loop, analyzer, ISP engine and final link remain.

A strict Darwin Clang link of 101 RKISP ARMv7 objects completed with --no-undefined. The output is ARM EABI5 and exports rkisp_cl_{init,prepare,start,stop,deinit,set_frame_params}. SHA-256 fa6e4b9d444b203507f7264f72420910280b4a66f7d032a6a119922aaa42a942. The probe links tinyxml2 dynamically, adding one DT_NEEDED entry relative to r18. Soong integration should use the static tinyxml2 variant from the original build definition, then rerun the comparison.

Recompiled TinyXML2 from the AOSP tree and relinked with its thin archive, retaining --no-undefined. The sorted DT_NEEDED list now matches r18 exactly. Diagnostic ARMv7 ELF SHA-256: 488d568e69e8683eedbba84a6e4c259e45e9bdaf752f104485e349272375b543. Full Soong integration and sensor runtime remain open.

The normal Soong build installed the ARMv7 librkisp. Comparing dynamic symbols by exact name, the reference camera.rk30board imports eight symbols also exported by the reference librkisp. The source-built Soong librkisp exports all eight. This verifies symbol availability only. It does not verify struct ABI or sensor behavior.
- _ZN19RkCamera3VendorTags18get_vendor_tag_opsEP14vendor_tag_ops
- rkisp_cl_deinit
- rkisp_cl_init
- rkisp_cl_prepare
- rkisp_cl_set_frame_params
- rkisp_cl_start
- rkisp_cl_stop
- rkisp_construct_iq_default_metadatas

The Android 10 Rockchip JPEG tree at 72b3537df45b9f20c93c9c1031aaaa73733924a2 provides the hardware encoder headers but no libjpeghwenc implementation or build target. The companion Rockchip VPU tree at 7b64b964ad4701c03a7497f8c908bec0518eef5d defines libvpu from sources in common/Android.mk and declares libion, libcutils and liblog. VPU linkage and an encoder implementation or verified Rockchip binary input are still required.

The r18 libvpu ELF depends on libmpp.so and libstdc++.so; its dependency list does not include libion or libcutils. The legacy Android 10 librkvpu build definition above is therefore a source candidate, not an exact dependency match. The Rockchip MPP tree at 9b56348cc61393c84662e6d6dd78feae67773a36 has a legacy VPU API and allocator sources to compare next. The camera HAL imports create_vpu_memory_pool_allocator and release_vpu_memory_pool_allocator plus hw_jpeg_encode from the hardware JPEG path. The earlier RK3288 JPEG tree at d9a9a6e0971aa63a1ab66e1360bb74dd33b99275 also supplies only encoder headers.

The pinned Rockchip MPP revision 9b56348cc61393c84662e6d6dd78feae67773a36 defines a separate VPU_SHARED target in mpp/legacy/CMakeLists.txt linked dynamically to MPP_SHARED. Its legacy C sources contain both allocator entry points imported directly by the r18 camera HAL and all nine VPU symbols imported by libjpeghwenc. This identifies the source route for the MPP-backed VPU interface. The Android ARMv7 link and runtime ABI remain to be tested.
