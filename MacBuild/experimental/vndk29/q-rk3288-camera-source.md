# RK3288 camera source baseline

MNG r18 registers HIDL 2.4 external/0 and legacy/0 providers. Android 17 retains both provider service targets. The legacy provider requires camera.rk30board.so, which in the reference image depends on librkisp, libjpeghwenc, libvpu, librga, libsync_vendor and the Android camera/UI libraries. Building the provider services alone cannot replace the Rockchip camera module.

Source candidates inspected on GitHub:

- TinkerBoard-Android/rockchip-android-rk-hardware-rk29-camera at 527504611218751e6cd06e00ea92ff6665f5f6f9 (n-mr1-rk3288-tb).
- TinkerBoard-Android/rockchip-android-hardware-rk29-camera_engine_rkisp at a0963760c31baa33e1fb0fffbce4d123d8e901a5 (android10-rk3399).
- TinkerBoard-Android/rockchip-android-hardware-rk29-camera_v3 at 51ec22a8dfde453dfb92bdef1cff9937fd0fce19 (android10-rk3399).
