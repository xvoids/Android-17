# VNDK 29 Bash staging and APEX packaging probe

build-vndk29-apex.sh completed on Darwin ARM64 using a temporary target layout populated with the previously compiled graph payload. The Bash staging selected all 251 libraries, then apexer and signapk produced the signed output. zipalign and avbtool verification passed as part of the command.

Output SHA-256: 8a365cc4c8bcaba340e34fa32f096ad66c7a89671707aeb761e5bf2e9adfeff1. This run used the diagnostic AVB key and AOSP test APK key. It verifies packaging with existing libraries, not compilation of those libraries, fresh download, release identity, or the absence of an embedded Python interpreter in host tools.

