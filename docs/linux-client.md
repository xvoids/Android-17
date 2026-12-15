# Tablet Client для K518 TEST OTA 5 на Linux

Запускайте после `tools/test-linux` из того же клона Android-17. Укажите его рабочий каталог в `work`. Нужны Linux x86-64, Bash, CMake 3.31.6, Ninja 1.11, C-компилятор, file, jq, Git, gh с доступом на чтение, OpenSSL, shasum и стандартные GNU utilities. Задайте JAVA_HOME для JDK 17. В контрольном прогоне использован Debian OpenJDK 17.0.19.

На подготовленном SDK задайте ANDROID_SDK_ROOT и ANDROID_NDK_ROOT. Для установки инструментов через официальный Linux sdkmanager используйте следующие команды.

```bash
set -euo pipefail
sdkmanager --sdk_root="$ANDROID_SDK_ROOT" 'platforms;android-37.0' 'build-tools;35.0.1' 'ndk;30.0.16248370'
export ANDROID_NDK_ROOT="$ANDROID_SDK_ROOT/ndk/30.0.16248370"
tools/linux-client-check "$work" --build 2>&1 | tee "$work/reports/client.log"
export K518_SOURCE_TABLET_CLIENT_DIR=$(sed -n 's/^K518_SOURCE_TABLET_CLIENT_DIR=//p' "$work/reports/client.log")
test -n "$K518_SOURCE_TABLET_CLIENT_DIR"
(cd "$K518_SOURCE_TABLET_CLIENT_DIR" && sha256sum -c tabletSetup.sha256)
```

Контрольный прогон использовал официальные архивы Linux с проверкой SHA-1 из каталога Google. Для SDK 37.0 r2 SHA-256 файла android.jar равен `bf1b4387cc7ca94fc6ef684f040d9d16fbf16248e181819f020736ea2053f177`. Для Build Tools 35.0.1 SHA-256 файла lib/d8.jar равен `305622ad00535684534eb8f742cbf5e628a9abc09d8ea4d39d1babb95bf0cee5`.

## Что проверяет сборка

Без флага `--build` скрипт сверяет опубликованный пакет tabletSetup90-api37-test, якорь доверия, подпись манифеста, размеры и SHA-256 четырёх вложений. Исходный tabletSetup имеет SHA-256 `472e1c9bfcccebbb5dce1009578d4b763f5346a28d69e51ed2a2a9b6e534bd8c`. Итоговый установщик для MNG r18 использует отдельную ревизию и изменения bootstrap. Его ожидаемый SHA-256 равен `4c996446cca37bd4174c1654f226015b00d838f471f86bd79c3bdf8f511b89d5`.

| Вход | Ревизия |
|---|---|
| Tablet_client | `e0e9d70dc5dda93f301f0e7197978069b8ee6e4d` |
| База установщика | `c077ca8edae7bd9140c051e5a24f2188420e78f7` |
| bootstrap.c | `11fe18a90f4f6e340ba8646c8fd9450206f6767f` |
| Mongoose | `02bdbb9ed6f0a8f7c42228c6e7cb35d748b60551` |

Linux NDK и Darwin NDK r30 записывают разные строки Clang и LLD в незагружаемую секцию ELF `.comment`. В частности, файл tablet-client после Linux strip занимает 152740 байт, в подписанном пакете 152928 байт. При сборке фиксируются build ID по штатному рецепту порта. Для трёх ELF скрипт сохраняет необработанные результаты Linux в `payload/metadata-*/linux.elf`, проверяет атрибуты секции и требует полного совпадения двух копий после удаления только `.comment`. Затем генерирует метаданные подписанного выпуска из зафиксированных текстовых строк, проверяет их SHA-256 и обновляет только эту секцию. Эти строки описывают оригинальный выпуск. Для аудита фактически применённого компилятора Linux используйте сохранённые `linux.elf` и журнал Ninja. Бинарные секции из пакета в сборку не переносятся.

В конце штатные `cmp` проверяют все байты трёх ELF и JAR. Перед упаковкой повторно сверяются подписанные SHA-256. Ненулевой код любого этапа запрещает использовать выходной каталог. Проверка не запускает клиент на устройстве.

## Контроль 15 декабря 2026 года

В Codex Cloud повторный прогон в новом каталоге сборки занял 84,762 с по `time`, код выхода 0. Он использовал уже полученные в этой задаче исходники и инструменты. По секундному счётчику Bash сверка подписанного пакета заняла 2 с, проверка ревизий 1 с, компиляция и сравнение четырёх компонентов 50 с, пересборка и проверка установщика 31 с. Запись метаданных уложилась в тот же отсчёт. Время предварительной загрузки отдельно не измерялось.

| Файл | SHA-256 после сборки и проверки |
|---|---|
| tablet-client | `f01716502450aff2a1616d9c8d8d7239c258adc1e290e11581e85534610a30f9` |
| tablet-adapter.jar | `b435075efee99f13cb3529939d463dbc14dddef40858234f4cc5801ff5ec811d` |
| libtablet-input.so | `e592b0ebe137d8acbbe5e3ac7641560f9a6563236e89cb876c7410ddc870da79` |
| tablet-supervisor | `ee189bd585d81425fbde3da23ce2a00f0b3d5e04bd5d003f44e3e29e38f778ac` |
| tabletSetup для MNG | `4c996446cca37bd4174c1654f226015b00d838f471f86bd79c3bdf8f511b89d5` |
| qw1-setup-verifier.jar | `f0a661fee7045b7301507c2a827fe54fc343fa58d9fa7411b56fe3fb5318224d` |

Все четыре компонента совпали с подписанными вложениями. SHA-256 установщика совпал с записью для MNG. Для отдельного JAR проверяющего модуля зафиксирован полученный хеш без сравнения с внешним эталоном.
