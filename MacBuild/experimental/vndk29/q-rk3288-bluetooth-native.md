# Realtek Bluetooth vendor library ARMv7 compiler probe

Using the pinned Realtek source and current AOSP Bionic and Bluetooth headers, native Darwin Clang compiled 18 translation units to ARMv7. Four source units remain: hci_h5.c, rtk_btsnoop_net.c and userial_vendor.c use legacy MSG_* identifiers, and rtk_btservice.c has an implicit-int K&R parameter. Current AOSP hci_layer.h and stack/include/bt_types.h provide the event definitions to compare before adding a C compatibility header. Linking, firmware parity, and runtime validation remain open.

