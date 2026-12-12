# Native Realtek image check and RK3288 audio source baseline

The C11 APEX activation path returned COMPATIBLE on the Mac-built Realtek vendor and native VNDK EROFS system. The check is incremental and establishes image compatibility only.

APEX activated: 44
COMPATIBLE
4bec4374f97376f382871d720ef44666d3556f9e9e7fb6a1a27bf5dd1fe23a2d  system-native-vndk-matrix.erofs.img
cb65f085f21412b49eb2eaa44732ba2cd2933754560f13dae8c09ccb595c21ed  vendor1-realtek-prefix.img

Audio source candidate: TinkerBoard-Android/rockchip-android-rk-hardware-rockchip-audio at 997bbe87ff092f54fd0e271bb8fe75fd39833237. The RK3288 tinyalsa HAL builds audio_hw.c, alsa_route.c, alsa_mixer.c and audio_hw_hdmi.c. Its declared dependencies overlap the r18 primary HAL, but this tree enables TINKER_AUDIO and links libspeex statically while the K518 reference links libspeexresampler.so dynamically. Treat this as a porting input. K518 mixer routing and runtime behavior remain unverified.
