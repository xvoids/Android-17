# K518 Realtek Wi-Fi userspace with native Darwin Soong

The source preparation and K518 product patch built the ARMv7 libwifi-hal-rtk.a and linked it into both variants of android.hardware.wifi-service on macOS ARM64. Soong completed all 78 actions, including installation of both service variants into the staging tree.

Reproduce with prepare-realtek-wifi-hal.sh and q-k518-wifi-product.patch in this directory. The product fragment selects Realtek, enables the unified supplicant init entry and enables the vendor hostapd target. Verify all three executables in the packed vendor image and run VINTF before testing association. The Realtek Android HAL sends nl80211 vendor requests. Successful linking leaves kernel rtw88 compatibility unverified.

The diagnostic vendor image passed e2fsck and fits the 224 MiB Loader prefix. debugfs confirmed all three executable inodes: android.hardware.wifi-service (368576 bytes), wpa_supplicant (2669936 bytes), and hostapd (912192 bytes). Packed image SHA-256: cb65f085f21412b49eb2eaa44732ba2cd2933754560f13dae8c09ccb595c21ed.

On this Mac the internal disk ran out of shell scratch space. Resuming the generated graph with TMPDIR on the build volume completed hostapd. The vendor image packaging then failed because Darwin du lacks GNU -b. A PATH shim proved the replacement and q-build-image-darwin-du.patch rebuilt the image successfully without the shim.

Image-level checkvintf returned COMPATIBLE with the packed image above, the 5.10.275 kernel configuration, and the 973078528-byte EROFS system (SHA-256 4bec4374f97376f382871d720ef44666d3556f9e9e7fb6a1a27bf5dd1fe23a2d). Both exact Loader ranges passed validation and lie outside the two protected data regions. This incremental diagnostic run did not establish runtime Wi-Fi or MNG r18 vendor parity.
