# Проверка инструментов Linux для APEX VNDK 29

[Третий контроль Linux и ограничения сборки](linux-soong-results.md) · [Все этапы и попытки](linux-soong-timing.md)

На Debian 13 amd64 удалось собрать неподписанный контейнер с тестовым файлом и проверить его содержимое. Для этой проверки не нужны готовый APEX, системный образ, ключи или root. Файл из каталога `probe.*` содержит строку `probe` вместо библиотек VNDK. Не передавайте его в сборку системы или на устройство.

## Повторение

Начните с [подготовки рабочего каталога](linux-compact.md). Нужны проверенный `snapshot` после этапа `check` и метаданные профиля в `run/base`. Команды выполняются из клона проекта. Укажите абсолютный путь к подготовленному каталогу.

```bash
set -euo pipefail
work=/workspace/test-45
tools/linux-budget-run "$work" q-manifest -- tools/linux-apex-manifest "$work"
tools/linux-budget-run "$work" q-apex-host -- tools/linux-apex-host "$work"
```

Первая команда создаёт `run/apex-tools/apex_manifest.pb` штатным конвертером и проверяет его по схеме платформы. Файл `com.android.vndk-file_contexts` получен из `msft-mirror-aosp/platform.system.sepolicy` по ревизии `895c7f4dcaa61fbe3155c0c273db63cbda9cd1ac` из `default.xml`. Размер 100 байт соответствует инвентаризации APFS. SHA-256 по загруженным байтам равен `ae9950234ab6ee83cc62bb0210214cba6698b4797aade2a7cf042a8f38379f40`.

Вторая команда готовит `run/apex-host/bin` и проверяет инструменты на синтетическом примере в новом подкаталоге `run/apex-host/probe.*`. Она сверяет SHA-256 входов, в том числе сохранённых загрузок, до их использования. Ссылки на `snapshot` требуют сохранения рабочего пути. В системные каталоги ничего не устанавливается.

| Источник | Инструменты и проверка |
|---|---|
| Снимок платформы | `system/apex/apexer/apexer.py`, две схемы protobuf, `apex_manifest.py`, `mke2fs.conf`, `prebuilts/sdk/current/public/android.jar`, `zipalign` и `external/avb/avbtool.py` версии 1.4.0 |
| GitHub `msft-mirror-aosp/platform.build.soong` | `scripts/manifest.py` из ревизии `91abee29a72f8343802fddb7ee07c1e21016aeb9` |
| GitHub `aosp-mirror-neo/kernel_prebuilts_build-tools` | `linux_musl-x86` из ревизии `33535e49af1df9a799c646d73c25da16a366ddae` поставляет `mke2fs`, `e2fsdroid` и загрузчик `libc_musl.so` |
| Debian trixie amd64 | e2fsprogs, libext2fs2t64 и libss2 версии 1.47.2-3+b12 для `resize2fs`, `debugfs`, `e2fsck`. Пакет selinux-utils 3.8.1-1 поставляет `sefcontext_compile` |
| Debian sid amd64 | Локальная libpcre2-8-0 10.49-1 устраняет расхождение формата регулярных выражений между системной PCRE2 10.46 и `e2fsdroid` |
| Google Maven | `com.android.tools.build:aapt2:9.5.3-16666295`, вариант linux. Версия 2.20-16666295 прочитала таблицу ресурсов без предупреждений, которые выдал SDK Build Tools 35.0.1 |

Ревизии дополнительных инструментов закреплены в [сценарии](../tools/linux-apex-host). Для Debian при подборе пакетов проверены подписи InRelease утилитой sqv и хеши Packages.xz из подписанных индексов. SHA-256 для trixie равен `be3d7d96a040eda0505c1808cccc67f183bbc05dff0842c50f88e6c396557412`, для sid равен `3f68499a0fa03e06e14ee752b91df19feb3118a1a9057e78c2b991887e949c1d`. При исчезновении версий из текущего зеркала сверяйте байты архивных пакетов с SHA-256 в сценарии.

## Что удалось проверить 15 декабря 2026 года

Первый запуск `q-apex-host` занял 6,326 с, повторный с кешем 1,993 с. Оба завершились кодом 0. После двух запусков `run/apex-host` занимал около 22 МиБ. Оба раза совпали SHA-256 тестовых файлов.

| Файл | SHA-256 |
|---|---|
| `probe.img` | `fc07aba5a40bbd817afa0e6e32bfbc21e220d981bf596a6f4367ba21a7c3aa83` |
| `probe.unsigned.apex` | `f27768c1d579c4c6ff0e68e2cb9a23c35c52acac2ec2514c1d55018070c58790` |

Штатный тестовый режим `apexer --unsigned_payload` сформировал ext4 и архив. Проверены CRC архива, `e2fsck -fn`, содержимое `/lib/probe`, совпадение обоих экземпляров манифеста с входом, атрибуты SELinux `system_lib_file` и `system_file`. AAPT2 показал пакет `com.android.vndk.v29`, версию 1, minSdkVersion и targetSdkVersion 29. Входной android.jar дал compileSdkVersion 36 (Baklava). Для отдельной копии проверено выравнивание `zipalign -c 4096`.

## Извлечение штатного SignApk и упаковка библиотек

Для Linux требуются файлы исходного комплекта `prebuilts/sdk/tools/lib/signapk.jar` (3 379 107 байт) и `prebuilts/sdk/tools/linux/lib64/libconscrypt_openjdk_jni.so` (7 754 504 байта). Ревизия SDK a56cc077b21e184de5b51a21b39aa5285367b096 не найдена на двух зеркалах GitHub. Берите инструменты из проверенных частей APFS, не меняйте ревизию SDK. Этап qsdk сверяет метаданные с проверенным ранее манифестом и закрепляет SHA-256 обеих утилит. Если архив уже удалён через retire-kit, эта команда восстанавливает только нужные сегменты и проверяет каждый целиком до чтения. Получены 15 из 40 сегментов за 296,407 с, повторный трафик 7 664 159 815 байт. При обычном запуске вызывайте qsdk перед retire-kit.

После qmanifest и check выполните qhost и qsdk. Когда qcompile и qlink завершатся, используйте следующие команды.

```bash
./build-test-linux.sh "$work" qpayload
./build-test-linux.sh "$work" qpack
./build-test-linux.sh "$work" contents
./build-test-linux.sh "$work" policy
```

Команда qpack рассчитана только на 251 библиотеку из текущей сборки. Применяется опубликованная идентичность разработки AOSP по штатному сценарию порта. Материалы для подписи хранятся во временном закрытом каталоге. Упаковка предусматривает AVB для ext4, SignApk для контейнера, проверку сертификата, подписи, выравнивания, файловой системы, меток и содержимого. Команда policy копирует проверенный результат в одноразовое дерево TEST, затем выполняет исходную проверку происхождения. Отдельно проверяйте присутствие этого же файла в итоговой системе, когда она будет собрана.

## Подписанный результат TEST от 15 декабря 2026 года

Собрано 248 целей Soong и три библиотеки compiler-rt. В com.android.vndk.v29.apex размером 41 623 981 байт проверены APK v3, AVB SHA256_RSA4096 с деревом SHA-256, ext4, выравнивание и две метки SELinux. SHA-256 контейнера в этом прогоне `11863a419a572c120ab39df4b6ef61b22fb584b83fc06bbcd70b26eada1ae173`. Соответствие итоговой системе ещё требует проверки. Это подпись разработки AOSP.

При запуске без root debugfs rdump пытался менять владельцев копий. Для проверки используйте contents. Он извлекает файлы по отдельности через debugfs dump и сверяет 257 сумм, включая 251 библиотеку. qpayload занял 3,731 с, qpack 9,171 с, contents 1,124 с, policy 0,116 с. [Полный отчёт](linux-compact-results.md).
