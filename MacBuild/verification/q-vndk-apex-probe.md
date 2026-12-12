# Native Darwin ARM64 VNDK 29 APEX packaging probe

AOSP apexer packaged 251 source-built libraries with the MNG r18 manifest
and VNDK lists and the AOSP VNDK file contexts. Run apexer from the platform
root so aapt2 finds prebuilts/sdk/current/public/android.jar. For signapk,
use the AOSP Darwin ARM64 JDK explicitly and set java.library.path to the
native host lib64 directory. The shell's default Java selected x86_64.

The probe used a freshly generated test AVB key and the AOSP test APK
certificate. AVB footer and SHA-256 hashtree verification and ZIP alignment
passed. Extracted library and VNDK-list bytes matched the staging directory.

Offline checkvintf returned COMPATIBLE with both the reference and candidate
APEX trees, using the same extracted MNG r18 system/vendor, kernel config,
and repository K518 VINTF fragments. This was an extracted-tree check. It
does not exercise apexd activation, device linker behavior, release signing
or a clean system image rebuild.

Probe APEX SHA-256 `cbbf2ec76c7ee71f123347988b4a7940de68c8300a4ab4571c6132adda922347`.
