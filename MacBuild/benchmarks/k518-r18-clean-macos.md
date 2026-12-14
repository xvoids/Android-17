# K518 MNG r18 — clean native build on Apple Silicon

An empty directory on NVMe (SMB, private case-sensitive APFS) contained only the standalone script. Candidate mode selected the published kit below. All eight stages finished with status 0 in one run. The installed Xcode SDK failed the LLD probe and the script selected Command Line Tools SDK 26.1. No device write.

Bash 3.2 skipped the EXIT trap on normal pipeline return. The corrected final exit and original cleanup handler were replayed on these two mounted volumes, preserving compiler diagnostics and removing the private work directory. Both shasum and k518-restore --check passed on the exported kit. The verified source marker identifies build compatibility only. SELinux access for MNG and on-device behavior still require verification.

~~~
Ревизия порта K518: 9a183fe8ba211df9de10805f9fe3976a53efc299
Этап 1/8 завершён за 5 с
SOURCE_KIT tag=k518-source-kit-c02-lzma release=469784512 manifest=k518-verified-587fda1e95e9a8b3b94313b5fd1f609995ad1104.sha256 sha256=5cb1bf087aeddd0877027c525437cb231aa9bc2557e4ccd7b6d31c9b2d5b7843 port=9a183fe8ba211df9de10805f9fe3976a53efc299
Этап 2/8 завершён за 5368 с
Этап 3/8 завершён за 700 с
Этап 4/8 завершён за 181 с
Этап 5/8 завершён за 2772 с
Этап 6/8 завершён за 2008 с
SOURCE_INPUT_POLICY_KNOWN_EXCEPTIONS_CLEAR
Этап 7/8 завершён за 16178 с
Source VNDK 29 verified in raw system.img
VNDK 29 APEX in EROFS matches the build output
APEX activated: 44
COMPATIBLE
Этап 8/8 завершён за 358 с
cd0604e8eb3712b2b0f1391d6de2e709849b6f18305cf63eabb0d6691a51e15a  com.android.vndk.v29.apex
d07ad9e3f167dcd4f3fddd4bf68945f8b71cfc039ff601720f980e8cb5b9018b  images/boot.img
31364022c5c00f7930cdb01c10bdb19e6256b621ec46dff9fa5f6685da7d39e0  images/resource.img
2bc341aa7503e94aa5b6bd56a88ebcd8c8ef13a7114854dc2919329b194f6e50  images/system.img
2106fc65f28a224384604820752cacd0a9b996b2b9013a3cedf002d3a1f7f346  images/vendor1-prefix.img
~~~
