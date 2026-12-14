# Native ARMv7 Rockchip Wi-Fi control library

Source: radxa-pkg/aic8800 at `5a7b23b5e0b4f984718dedfa92bb4d85fa94be73`, `src/USB/patch/for_Rockchip/3229/Android10/orig/framework/opt/net/wifi/libwifi_hal/rk_wifi_ctrl.cpp`.
Source SHA-256: `8beb9aca234f66edba12048fb5f695e412fae2e9b1ba7f921e3d73d073f08c0f`.

The source and the MNG r18 reference identify RTL8723DS as SDIO 024c:d723.
For this source-only Darwin probe, provide the C-linkage declaration for
check_wifi_chip_type_string, drop unused cutils headers, and include stdio.h
and string.h explicitly. Compile using the Android 29 ARMv7 Bionic/libc++
and libbase headers. Link the matching compiler-rt arm/aeabi_memset.S object
to preserve the six reference ARM memory helper exports. Link with the
built libbase, libc++ and Android libc/libm/libdl LLNDK interfaces.

The resulting ELF identities and SONAME match. The static screen found all
nine reference exports, no additional exports, no missing exported object
sizes and no DT_NEEDED differences. This library is only one dependency of
MNG r18's Rockchip Wi-Fi HAL. Device startup and radio operation remain
unverified.
