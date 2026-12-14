# Native Realtek Wi-Fi HAL build probe

Source: TinkerBoard-Android/rockchip-android-hardware-realtek,
commit 4186ab6687e85043c725b7f6a5c40cd38cebbd9b, wlan/wifi_hal.

Build all eight C++ sources for armv7a-linux-androideabi29 using Android
17 wifi_legacy_headers, bionic, libcxx, libnl, liblog and libutils headers.
Drop the unused netlink-private/object-api.h and netlink-private/types.h
includes from rtw_wifi_logger.cpp, rtw_wifi_offload.cpp and rtw_wifi_rtt.cpp.
The Android 17 libnl tree no longer exports them. No private netlink
struct definition was needed to compile these translation units.

Native Darwin Clang compiled all eight objects. LLD linked ELF32 ARM EABI5
libwifi-hal-rtk.so with --no-undefined, using the Android 17 libnl, liblog,
libutils, libc++, libc, libm and libdl. It exports
init_wifi_vendor_hal_func_table and wifi_initialize.

The separate AOSP build reached 2770/2770. The Wi-Fi AIDL service and
wpa_supplicant were installed in vendor/bin/hw. Its hostapd build was the
Cuttlefish vendor APEX variant, so K518 product installation remains open.
The Realtek link probe does not establish kernel command support or runtime
compatibility with the K518 RTL8723DS driver.

Probe library SHA-256: `5df20dfeb7520817b5cfb1672e37cce15638c0d26622b61dc74e1f0e2c84b97f`.
