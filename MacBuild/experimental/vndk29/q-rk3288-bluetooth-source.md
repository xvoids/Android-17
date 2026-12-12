# RK3288 Bluetooth vendor source baseline

The r18 vendor registers android.hardware.bluetooth@1.0::IBluetoothHci/default. The implementation uses librkwifi-ctrl.so and the legacy libhidltransport.so, and its configuration chooses /dev/ttyS0. Modern AOSP still has the HIDL 1.0 service module, but service compilation alone does not supply the Realtek vendor transport.

The pinned TinkerBoard-Android/rockchip-android-hardware-realtek revision 4186ab6687e85043c725b7f6a5c40cd38cebbd9b includes rtkbt/code and associated firmware and vendor integration. The source-built librkwifi-ctrl ABI probe is recorded separately in this directory. The chipset firmware, UART permissions, HIDL transport migration and power sequencing need a joint check before including Bluetooth in a candidate image.


rtl8723ds_config: different to the r18 vendor bytes.

rtl8723ds_fw: different to the r18 vendor bytes.
