# RK3288 Bluetooth vendor source baseline

The r18 vendor registers android.hardware.bluetooth@1.0::IBluetoothHci/default. The implementation uses librkwifi-ctrl.so and the legacy libhidltransport.so, and its configuration chooses /dev/ttyS0. Modern AOSP still has the HIDL 1.0 service module, but service compilation alone does not supply the Realtek vendor transport.

The pinned TinkerBoard-Android/rockchip-android-hardware-realtek revision 4186ab6687e85043c725b7f6a5c40cd38cebbd9b includes rtkbt/code and associated firmware and vendor integration. The source-built librkwifi-ctrl ABI probe is recorded separately in this directory. The chipset firmware, UART permissions, HIDL transport migration and power sequencing need a joint check before including Bluetooth in a candidate image.


rtl8723ds_config: different to the r18 vendor bytes.

rtl8723ds_fw: different to the r18 vendor bytes.

Additional binary comparisons against the pinned source: BT/rtl8723d_fw is 53796 versus 51028 bytes in r18, and BT/rtl8723d_config is 18 versus 10 bytes. BT/rtl8723ds_fw is 57576 versus 54820 bytes and the Realtech firmware version words differ. BT/rtl8723ds_config is 44 versus 29 bytes. The BT and TV UART_2M DS configurations and TV DS firmware also differ. Neither generic suffix is an exact r18 firmware replacement.

The linux-firmware mirror at 711d3297bac870af42088a467459a0634c1970ca also differs: rtl8723d_fw.bin is 47028 bytes instead of 51028, and the 10-byte rtl8723d_config.bin has a different SHA-256 from the 10-byte r18 configuration. These files are not byte-identical replacements.
