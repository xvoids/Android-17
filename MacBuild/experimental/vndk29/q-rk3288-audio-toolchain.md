# RK3288 audio HAL compiler compatibility

The baseline Android 17 build used the AOSP tinyalsa pcm_config, which lacks the Rockchip flag member, and the old audio header included speex/speex.h even though its denoise declarations come from speex_preprocess.h. Removing the obsolete header and designated flag initializers let the original Soong ARMv7 compiler command produce an EABI5 object. The Rockchip direct_mode selection still exists, but IEC61937 HDMI passthrough must be validated separately because the removed initializer used to supply an NLPCM flag to the old vendor tinyalsa library. Denoise support uses a static module built from the existing AOSP SpeexDSP sources. Full linking remains under test.

