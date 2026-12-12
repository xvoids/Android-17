# RK3288 audio HAL compiler compatibility

The baseline Android 17 build used the AOSP tinyalsa pcm_config, which lacks the Rockchip flag member, and the old audio header included speex/speex.h even though its denoise declarations come from speex_preprocess.h. Removing the obsolete header and designated flag initializers let the original Soong ARMv7 compiler command produce an EABI5 object. The Rockchip direct_mode selection still exists, but IEC61937 HDMI passthrough must be validated separately because the removed initializer used to supply an NLPCM flag to the old vendor tinyalsa library. Denoise support uses a static module built from the existing AOSP SpeexDSP sources. Full linking remains under test.


The first HAL link required the residual echo function called from preprocess.c. Adding SpeexDSP mdf.c supplied the symbol. A strict direct link reused the exact Soong link command and appended the new ARMv7 object, with output redirected to a separate file. The resulting ARM EABI5 shared object had the same DT_NEEDED set as the r18 reference and exported HMI and speex_echo_get_residual. The normal Soong build and physical playback are separate checks.

Normal native Soong run completed all 13 actions and installed the stripped ARM EABI5 HAL at vendor/lib/hw/audio.primary.rk30board.so. Its DT_NEEDED list matched the reference r18 HAL exactly. SHA-256: 9019cc21349339c870003ea1a131c875aad4868e61b5d9083c1d704cee85b5bb. Inclusion in the final vendor image requires the matching audio service, interfaces and board routing configuration.
