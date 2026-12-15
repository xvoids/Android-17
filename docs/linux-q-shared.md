# Linux · библиотеки compiler-rt для VNDK 29

У профиля TEST есть 248 целей Soong и ещё три библиотеки compiler-rt. Сценарий `tools/linux-q-shared` разделяет компиляцию объектов и линковку этих трёх библиотек. Он не подписывает APEX и не изменяет дерево исходников или профиль.

## Порядок запуска

Выполняйте из корня репозитория после подготовки Q, статических ARM-библиотек, Linux Clang r584948b, снимка заголовков и нативного графа Soong. Переменная `work` обозначает абсолютный путь к общему каталогу Linux-сборки без пробелов. Пользовательские ограничения диска и общая точка отсчёта берутся из его отчётов.

```bash
set -euo pipefail
work=/srv/k518/run
tools/linux-budget-run "$work" q-shared-objects -- tools/linux-q-shared "$work" objects
```

Эту команду можно выполнить во время qcompile. Каталог `$work/run/q-shared/objects` публикуется только после проверки ARM ELF и SHA-256. Повторная команда сверяет сохранённые результаты. При изменении исходников, инструментов или рецепта используйте чистый рабочий каталог.

После успешной компиляции целей Soong запустите линковку.

```bash
tools/linux-budget-run "$work" q-shared-link -- tools/linux-q-shared "$work" link
```

Сценарий читает имя графа из `reports/native-dir`. Требуются следующие файлы внутри его `.intermediates`.

| Путь модуля | Вариант | Файл |
|---|---|---|
| bionic/libc/crtbegin_so | android_arm_armv7-a-neon_vendor | crtbegin_so.o |
| bionic/libc/libc.llndk | android_arm_armv7-a-neon_vendor_shared | libc.so |
| bionic/libdl/libdl.llndk | android_arm_armv7-a-neon_vendor_shared | libdl.so |
| system/core/liblog/liblog.llndk | android_arm_armv7-a-neon_vendor_shared | liblog.so |
| external/libcxx/libc++ | android_arm_armv7-a-neon_vendor_shared | libc++.so |

Если чего-то не хватает, команда перечисляет отсутствующие файлы и возвращает код 3 до запуска LLD. Сохраните объекты, завершите qcompile и повторите только `link`. Подстановка библиотек из других прошивок не предусмотрена. Ожидаемые результаты в `run/q-shared/payload` — `libclang_rt.scudo_minimal-arm-android.so`, `libclang_rt.scudo-arm-android.so` и `libclang_rt.ubsan_standalone-arm-android.so`. Манифест `payload.sha256` хранится рядом с каталогом. Перед использованием необходима отдельная проверка ABI, сборка и проверка APEX.

## Источники и проверка

Исходный рецепт порта 9a183fe8 находится в `MacBuild/experimental/vndk29/build-q-shared-runtimes-probe.sh`. Версии GCC 4.9 и compiler-rt закреплены в сценарии. Из разреженного дерева GCC может отсутствовать объект `gcc-4.9/gcc/ginclude/unwind-arm-common.h`. В этом случае скрипт получает только blob `65b50bce728831dc4e1da1fe7ae4b942cb0d847e` через GitHub `aosp-mirror-neo/toolchain_gcc`, сверяет его с записью дерева GCC и вычисляет Git SHA заново. Исходный репозиторий не изменяется.

В Linux используются проверенные заголовки Clang 22, Clang и LLD 22.0.1. Сохранены списки исходников, карты экспортируемых символов и параметр `--no-undefined` исходного рецепта. Компиляция последовательная, для LLD установлен предел в два потока.

15 декабря 2026 г. подготовка объектов заняла 12,547 с. Получены 59 объектов Scudo Minimal, отдельный new-delete.o, 26 дополнительных объектов полной версии и 15 объектов UBSan. Проверены 101 ARM ELF и два архива gcc-rt.a по 219 записей. Результат занимает около 1,5 МиБ. Clang выдал 14 предупреждений в старом GCC, включая два об атрибуте __noclone__ и 12 об использовании PC или LR в ассемблере. Проверка повторного использования заняла 0,248 с. Предварительный запуск линковки за 0,257 с обнаружил отсутствие всех пяти входов. Их цели подтверждены по targets.txt. Успешная линковка и комплектность APEX этим измерением не подтверждены.

Повторная проверка в том же прогоне через qlibs завершила 81 команду Ninja за 19,988 с. Все пять входов собраны. Этап qlink за 0,782 с скомпоновал три ARM-библиотеки и проверил их SONAME и SHA-256. Манифест результатов лежит в run/q-shared/payload.sha256. Это три из 251 обязательной библиотеки.

Этап qmanifest использует конвертер и схему из проверенного комплекта AOSP, protoc 33.5 и Python protobuf 6.33.5. Он проверяет обратное чтение, имя com.android.vndk.v29, версию 1 и отдельно получает com.android.vndk-file_contexts из закреплённой ревизии system/sepolicy. Проверяйте целиком весь набор через qpayload после qcompile. До получения всех целей сценарий возвращает 3 и сохраняет список пропусков в reports/missing-libraries.txt. Даже успешная проверка payload не заменяет сборку, подпись, проверку AVB и включение APEX в систему.

## Сборка хостовых генераторов RenderScript

Последние четыре цели Soong зависят от инструментов хоста. В этом прогоне после 244 библиотек остались libRSCpuRef.so, libRSDriver.so, libRS_internal.so и libbcinfo.so. Для продолжения сохраняйте каталог графа и вызывайте qcompile повторно. Значение знаменателя Ninja может меняться при уточнении зависимостей.

* Для flex задавайте M4 из проверенного дерева build-tools. Сценарий переводит явный комментарий FALLTHROUGH в сгенерированном spec.c в атрибут C.
* Линковка Linux x86_64 использует Debian libncurses.so.6 и libtinfo.so.6. Это не меняет Android ARM.
* Для хостового clang-tblgen у старой версии LLVM и Clang 22 расходятся требования к копированию std::pair. В выделенной копии SmallVector.h используются std::uninitialized_copy и размещающее создание объекта. В DenseMap.h счётчик, проверяемый в assert, отмечен maybe_unused для конфигурации NDEBUG. Исходные хеши проверяются перед применением. Оба заголовка подключаются через -include только для этого генератора, сохраняя диагностику компилятора.
