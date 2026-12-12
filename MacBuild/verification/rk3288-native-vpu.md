# Rockchip MPP and VPU on Mac ARM64

Rockchip MPP source revision 9b56348cc61393c84662e6d6dd78feae67773a36 built with native macOS CMake, Ninja and Android NDK r30 for armeabi-v7a/API 29. Configure with MPP_PROJECT_NAME=mpp, VPU_PROJECT_NAME=vpu and BUILD_TEST=OFF, then build target vpu. Both outputs are ELF32 ARM EABI5.

The source-built libvpu exports all eleven symbols in the intersection of r18 libvpu exports and camera.rk30board/libjpeghwenc imports. Its direct dependencies are libdl, libmpp, libm and libc. This verifies symbol availability. Runtime ABI, the JPEG encoder implementation and use in the full vendor build remain open.

- libvpu.so SHA-256: 23dd611c42039b5a9c7aa865030f9cad85ce681d0b230d5b5743b4d9f2bc28ad
- libmpp.so SHA-256: dbb2bfb8f6878c491a2f6c5753b14cbde39dfcbbfe6618a279df7e1ef0000144

## Device node access on TEST

The live RK3288 TEST exposes /dev/mpp_service with mode 0600, owner mediacodec, group root and SELinux type video_device. /system/etc/ueventd.rc imports /vendor/etc/ueventd.rc, which contains that exact rule. The separate legacy /vendor/ueventd.rc lists mode 0666 but is outside the observed import chain. The legacy and external camera providers run as cameraserver with supplementary groups audio, camera and input (the external service also declares usb). The legacy provider's effective capabilities do not include DAC override. Consequently, its direct open of this node would fail DAC even if SELinux permits it. The source-built kernel enables ROCKCHIP_MPP_SERVICE and ROCKCHIP_MPP_VEPU1. This was read-only inspection. No JPEG encode on TEST was invoked.

## Source-built encoder test

With the same configuration, pass -DMPI_ENC_TEST=ON and build target mpi_enc_test. BUILD_TEST alone does not override each test's existing CMake cache entry. The output is an ARM EABI5 ELF32 PIE with interpreter /system/bin/linker and dynamic dependencies libmpp, liblog, libm, libdl and libc. SHA-256 e9d80fd8f561a7f3ed2e4b201f87848b9b7c3c1a462162b72f8aa11e14584c2e. The executable was built and inspected on Mac. Device encoding, camera UID access and EXIF and thumbnail handling remain unverified.
