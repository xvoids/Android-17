# K518 Realtek Wi-Fi userspace with native Darwin Soong

The source preparation and K518 product patch built the ARMv7 libwifi-hal-rtk.a and linked it into both variants of android.hardware.wifi-service on macOS ARM64. Soong completed all 78 actions, including installation of both service variants into the staging tree.

Reproduce with prepare-realtek-wifi-hal.sh and q-k518-wifi-product.patch in this directory. The product fragment selects Realtek, enables the unified supplicant init entry and enables the vendor hostapd target. Verify all three executables in the packed vendor image and run VINTF before testing association. The Realtek Android HAL sends nl80211 vendor requests. Successful linking leaves kernel rtw88 compatibility unverified.
