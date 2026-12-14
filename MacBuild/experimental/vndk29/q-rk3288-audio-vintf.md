# K518 native vendor with HIDL audio

The Mac-built vendor includes audio.primary.rk30board, the current AOSP audio service and the audio core and effect HIDL 5.0 implementations. debugfs confirmed that the final manifest declares both 5.0 factories and that the build property selects rk30board. The image passed e2fsck and checkvintf through the native C11 APEX activation path. Audio routing and physical output remain unverified.

~~~text

system.img 973078528 / 973078528 bytes, Loader LBA [737280, 2637824), Linux LBA [745472, 2646016)
vendor1-prefix.img 234881024 / 234881024 bytes, Loader LBA [5554176, 6012928), Linux LBA [5562368, 6021120)
Protected Linux LBA ranges /data [2646016, 4939776), factory userdata [6041600, 30535680)
APEX activated: 44
COMPATIBLE
4bec4374f97376f382871d720ef44666d3556f9e9e7fb6a1a27bf5dd1fe23a2d  system-native-vndk-matrix.erofs.img
0bab1b031704f8f04ccbae60cdaf1de2d0ed0768d3a9729fdcee49b6b619d3ba  vendor1-audio-manifest-prefix.img
~~~

The diagnostic build-test-macos.sh source staging block also passed on a new fixture with its actual sandbox profile, including the restrictions on Python execution and writes outside the workspace. Both upstream source prepare scripts and both product/manifest patches succeeded. The resulting vendor.mk and manifest.xml byte-matched the source tree used for the image above.
