# Q Wi-Fi Supplicant construction vtable

Clang 22 emits the same 116-byte weak construction vtable with a different Itanium substitution encoding. Compiling the ARMv7 translation unit with clang ABI compatibility levels 9, 11 and 17 still emits the new spelling. Renaming the relocatable object symbol with llvm-objcopy preserves its size, type and binding. Relinking the vendor ARMv7 shared library with the renamed object passed the ELF header, SONAME and export screen. All 1481 reference exports, object name/size pairs and DT_NEEDED entries match. Four additional weak function exports remain. This is diagnostic relinking; the native build integration and device runtime are pending.

    _ZTCN7android8hardware11BpInterfaceINS0_4wifi10supplicant4V1_029ISupplicantP2pNetworkCallbackEEE0_NS4_29ISupplicantP2pNetworkCallbackE
    construction vtable for android::hardware::wifi::supplicant::V1_0::ISupplicantP2pNetworkCallback-in-android::hardware::BpInterface<android::hardware::wifi::supplicant::V1_0::ISupplicantP2pNetworkCallback>
    _ZTCN7android8hardware11BpInterfaceINS0_4wifi10supplicant4V1_029ISupplicantP2pNetworkCallbackEEE0_S5_
    construction vtable for android::hardware::wifi::supplicant::V1_0::ISupplicantP2pNetworkCallback-in-android::hardware::BpInterface<android::hardware::wifi::supplicant::V1_0::ISupplicantP2pNetworkCallback>
