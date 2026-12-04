# Android17_MNG r18

Родитель — принятый на TEST system r17. Нативный установщик сохраняет набор доработок c077ca8edae7bd9140c051e5a24f2188420e78f7, которым был собран установленный r17. Файл src/bootstrap.c получен из merge-коммита 11fe18a90f4f6e340ba8646c8fd9450206f6767f репозитория xvoids/Tablet_client. Изменён порядок fchmod и fchown при сохранении bootstrap-файла.

Цель tabletSetup собрана локально для armeabi-v7a с конфигурацией r11 (NDK android-28, Release, TABLET_BUILD_API37_CAPTURE и TABLET_BUILD_TOOLS, прежние подписанный payload и mongoose). После llvm-strip скрипт tools/repack-mng-r18 меняет только system/system_ext/bin/qw1-tablet-setup на основе полного проверенного образа r17. SHA-256 r18 a93d88d5153e7fe1876a8a530c23e63ccdaebe54c65db2984b8bdf24cac960be.
