# Rockchip MPP and VPU on Mac ARM64

Rockchip MPP source revision 9b56348cc61393c84662e6d6dd78feae67773a36 built with native macOS CMake, Ninja and Android NDK r30 for armeabi-v7a/API 29. Configure with MPP_PROJECT_NAME=mpp, VPU_PROJECT_NAME=vpu and BUILD_TEST=OFF, then build target vpu. Both outputs are ELF32 ARM EABI5.

The source-built libvpu exports all eleven symbols in the intersection of r18 libvpu exports and camera.rk30board/libjpeghwenc imports. Its direct dependencies are libdl, libmpp, libm and libc. This verifies symbol availability. Runtime ABI, the JPEG encoder implementation and use in the full vendor build remain open.

- libvpu.so SHA-256: 23dd611c42039b5a9c7aa865030f9cad85ce681d0b230d5b5743b4d9f2bc28ad
- libmpp.so SHA-256: dbb2bfb8f6878c491a2f6c5753b14cbde39dfcbbfe6618a279df7e1ef0000144
