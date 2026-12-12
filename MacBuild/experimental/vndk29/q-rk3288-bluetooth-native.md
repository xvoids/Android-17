# Realtek Bluetooth vendor library ARMv7 compiler probe

Using the pinned Realtek source and current AOSP Bionic and Bluetooth headers, native Darwin Clang compiled 18 translation units to ARMv7. Four source units remain: hci_h5.c, rtk_btsnoop_net.c and userial_vendor.c use legacy MSG_* identifiers, and rtk_btservice.c has an implicit-int K&R parameter. Current AOSP hci_layer.h and stack/include/bt_types.h provide the event definitions to compare before adding a C compatibility header. Linking, firmware parity, and runtime validation remain open.


The second pass typed rtk_socket_accept(int socketfd) and compiled the old C event identifiers with the legacy HCI values: event mask ff00, incoming event/ACL/SCO/error 1000/1100/1200/1300 and outgoing ACL/SCO 2100/2200 (hex). All 22 units compiled. A strict --no-undefined link against the Android vendor libraries and compiler runtime produced an ARM EABI5 libbt-vendor.so exporting BLUETOOTH_VENDOR_LIB_INTERFACE. SHA-256: 5f092f6382efa1481f0820d6065036b3fae03a55b5652929d86be395bbd7dcaf. This direct probe still used the build-tree Android compiler runtime archive. Soong integration, board UART startup and r18 firmware equivalence remain open.

The r18 ext4 image contains both /vendor/lib/libbt-vendor.so (37412 bytes) and /vendor/lib/libbt-vendor-realtek.so (156048 bytes). Both include BLUETOOTH_VENDOR_LIB_INTERFACE. The smaller library contains chipset-selection text and the vendor configuration path, while the Realtek implementation contains the D/DS firmware selectors. Current AOSP HIDL 1.0 calls dlopen on libbt-vendor.so followed by dlsym on BLUETOOTH_VENDOR_LIB_INTERFACE. Naming the direct Realtek port libbt-vendor.so matches that loading contract, with chipset selection behavior still to validate. Both init services use the Bluetooth user and group; modern AOSP adds the HIDL interface declaration and uses HighPerformance task profiles.

The direct port reads /vendor/etc/bluetooth/rtkbt.conf. The upstream file chooses USB detection with fallback to /dev/ttyS1:H5, whereas r18 sets BtDeviceNode=/dev/ttyS0. In the port parser a bare UART path defaults to H5. Upstream puts Bluetooth logs under /data/vendor/bluetooth, while r18 uses /data/misc/bluedroid. Retaining the K518 UART path is required for a hardware-equivalent candidate. The current unmodified test-vendor ueventd.rc has no explicit ttyS0 or rfkill entry, so permissions must be checked against the effective Android device contexts and init configuration.

The r18 Bluetooth UART ownership comes from vendor/etc/init/hw/init.connectivity.rc on zygote-start: ttyS0 is bluetooth:net_bt with 0660; the rule also adjusts rfkill0 type/state, and r18 labels the rfkill subtree rk_bluetooth_file. Android 17 already has hal_bluetooth access to hci_attach_dev and sysfs_bluetooth_writable labels for the rfkill state paths. Use the existing narrow Android 17 types and verify the actual kernel UART/rfkill paths before porting ownership. Do not copy the other broad legacy init permissions.

Normal Darwin ARM64 Soong/Ninja completed all 97 actions. It installed ARM EABI5 lib/libbt-vendor.so (SHA-256 175741a2b63ca829004284943bcb4c869bea88c566f4959f9f68d42ebea01cfd), lib/hw/android.hardware.bluetooth@1.0-impl.so (1d2ee7efc25c15015585a544119046c9c42fded6d76836b9442edbd3c562de20) and bin/hw/android.hardware.bluetooth@1.0-service (f1a27954681f00fb43e25a0e22e426ef97b8a55ca10d01a8d494141e2f0eba02) in the vendor staging tree. The stripped vendor library retains the dynamic BLUETOOTH_VENDOR_LIB_INTERFACE export. This does not verify controller firmware, UART permissions, device registration or discovery.

The diagnostic Bluetooth vendor image contains all three staged executables/libraries and declares IBluetoothHci/default. e2fsck passed. Native C11 APEX activation and checkvintf returned the result below. No device flash or hardware init was performed.


~~~text

system.img 973078528 / 973078528 bytes, Loader LBA [737280, 2637824), Linux LBA [745472, 2646016)
vendor1-prefix.img 234881024 / 234881024 bytes, Loader LBA [5554176, 6012928), Linux LBA [5562368, 6021120)
Protected Linux LBA ranges /data [2646016, 4939776), factory userdata [6041600, 30535680)
APEX activated: 44
COMPATIBLE
4bec4374f97376f382871d720ef44666d3556f9e9e7fb6a1a27bf5dd1fe23a2d  system-native-vndk-matrix.erofs.img
a2ca5327bbc651180337e6526494311afeda5d2a2987f0125bbe943b5a2478af  vendor1-bt-prefix.img
~~~
