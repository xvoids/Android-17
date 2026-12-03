---
name: android_build
description: Сборка Android 17 (API 37) для TCN K518-C-V1.7 на RK3288W, воспроизведение релиза, сборка Rust на Mac ARM64 и проверка образов system и vendor1. Применять для сборки и диагностики инструментов этого порта.
---

# Android 17 для TCN K518

Сначала уточни по задаче, нужен ли проверенный установочный комплект, новая компиляция платформы или только компилятор. Зафиксируй SHA и состояние соответствующей ветки. В исходной проверке использовались следующие точки входа в приватный [xvoids/Android-17](https://github.com/xvoids/Android-17):

| Что собирать | Где находятся команды и исходники |
|---|---|
| Принятый комплект для TEST | [релиз k518-a17-build16-r1](https://github.com/xvoids/Android-17/releases/tag/k518-a17-build16-r1), манифесты хешей и инструменты из соответствующего тега |
| Rust, ARMv7 std, Soong, Ninja и патчи Darwin | [MacBuild и README.MD](https://github.com/xvoids/Android-17/tree/e8e696be3bbafff056441b228d80fb2b43175ab5/MacBuild), ветка macbuild/darwin-arm64-prototype, [PR 5](https://github.com/xvoids/Android-17/pull/5) |
| Исходная сборка system и vendor | [порт K518](https://github.com/xvoids/Android-17/tree/b3f32a96d8102e9467f5de8139a469c3413cdc8d), ветка source/k518-system-vendor, [PR 1](https://github.com/xvoids/Android-17/pull/1). Здесь находятся default.xml, aosp/, tools/, kernel/, radio/, thermal/, vendor/ и system/. |

## Рабочее место и хранение

Правило пользователя: «вся работа сохраняется на гит, на локальном компьютере разрешены только временные файлы и папки строго по месту нахождения папки проекта, по окончании работы воспроизводимые результаты публикуются на гит и локальные файлы временные удаляются». Это касается клонов, исходников, образа APFS, точки монтирования, инструментов, журналов, out и кэшей сборки. Например, из подтверждённого корня проекта в Bash:

```bash
PROJECT=$(pwd -P)
WORK=$(mktemp -d "$PROJECT/.android-build.XXXXXX")
mkdir -p "$WORK"/{tmp,cache,go-cache,cargo,rustup}
export TMPDIR="$WORK/tmp" XDG_CACHE_HOME="$WORK/cache" GOCACHE="$WORK/go-cache"
export CARGO_HOME="$WORK/cargo" RUSTUP_HOME="$WORK/rustup"
```

Проверь также настройки кэшей конкретных инструментов и расположение диска VM, если создаёшь её для задачи. Для AOSP на Mac нужен регистрозависимый том и физический путь без пробелов: macbuild проверяет результат pwd -P. Если текущий путь проекта содержит пробелы, установи совместимость рабочего пути до скачивания AOSP. При отсутствии подходящего пути внутри проекта согласуй расположение проекта с пользователем. Контролируй свободное место физического SSD и пик использования рабочего тома отдельно. Соблюдай заданный бюджет. Пик завершённого прогона указывай только при наличии обоих готовых образов. Действующую параллельную сборку веди в её собственном дереве.

В примерах PORT — временный клон исходного порта, MAC — тот же клон с каталогом MacBuild (MAC="$PORT"), AOSP — отдельное дерево соответствующей ОС, RUST_WORK — каталог сборки компилятора. Размещай их под WORK, на нужной файловой системе. Клонируй через gh repo clone или git clone и проверь HEAD по выбранному SHA.

## Компилятор для Apple Silicon

Установленные предпосылки, точные версии SDK и порядок применения патчей проверяй в MacBuild/README.MD. Скрипты используют закреплённые версии и проверяют архивы. В подготовленном AOSP нужны Android Clang r584948b для Darwin и ресурсы Clang для Android ARM. Пример выполнения в Bash:

```bash
MB="$MAC/MacBuild"
RUST_WORK="$WORK/rust"
"$MB/build-native-rust" "$RUST_WORK"
"$MB/build-armv7-rust" "$RUST_WORK" "$AOSP"
RUSTC="$RUST_WORK/rustc-1.93.1-src/build/aarch64-apple-darwin/stage1/bin/rustc"
arch -arm64 "$RUSTC" -vV
arch -arm64 "$RUSTC" --edition=2018 --target armv7-linux-androideabi \
  --crate-name cfg_if --crate-type rlib \
  "$AOSP/external/rust/android-crates-io/crates/cfg-if/src/lib.rs" -o "$WORK/libcfg_if.rlib"
```

Для этой ревизии ожидаются host aarch64-apple-darwin, Rust 1.93.1-dev и LLVM 21.1.8. Второй скрипт также компонует тестовую библиотеку с Android std и проверяет ELF32 ARM, экспорт и libc.so. Для запуска через Soong установи полученный комплект stage1 с bin/ и lib/ в изолированное дерево AOSP по пути prebuilts/rust-toolchain/darwin/1.93.1, сохрани хостовые и целевые rustlib. Проверь rustc и clippy-driver с arch -arm64. Для диагностики памяти следуй setup-rust-asan и его тесту redzone.

## Получить прошивку или пересобрать разделы

**Восстановимый выпуск.** В отдельном клоне тега k518-a17-build16-r1 выполни `./tools/assemble`, затем `(cd out && ./tools/k518-restore --check)`. Сверь четыре образа по images.sha256. Это путь получения принятой прошивки из закреплённых компонентов GitHub Release. Команды сборки и проверки не дают разрешения на запись в TEST.

**Сборка платформы из исходников на Linux x86-64.** Из клона PORT запусти `"$PORT/tools/aosp-build" "$AOSP"` на пустом регистрозависимом томе. Скрипт синхронизирует закреплённый manifest, накладывает изменения K518, добавляет Thermal HAL и часовые пояса, выполняет lunch aosp_arm-cp2a-userdebug, проверяет API 37 и собирает systemimage, vendorimage и simg2img. После успешной сборки промежуточные образы ищи в out/target/product/generic/. Для пересборки ядра принятого выпуска см. README.md порта, tools/fetch и kernel/rebuild.sh.

Для финального system подготовь совместимые модули Wi-Fi через radio/build с исходниками и настроенным выходом **того же ядра**, а также требуемую микропрограмму по system/prepare.py. Определи формат промежуточного system.img, преобразуй sparse в raw посредством simg2img, если требуется. Под Linux с правами для loop mount выполни `"$PORT/system/pack" "$RAW_SYSTEM" "$RADIO_DIR" "$OUTPUT/system.img"`. Скрипт формирует EROFS длиной 973078528 байт. Для vendor сверь состав Rockchip/Mali, конфигурацию OMX и медиа через vendor/check-media. Выход AOSP vendor.img сам по себе ещё не подтверждает готовность vendor1-prefix.img. После сборки systemimage, vendorimage, checkvintf и simg2img штатная команда Linux под root — `"$PORT/tools/finish-k518-images" "$AOSP" "$RADIO_DIR" "$NEW_OUTPUT"`. Передай новый выходной каталог внутри проекта. Сохрани код завершения и vintf.log. Для восстановления принятого vendor1 используй tools/assemble с манифестом релиза. Длина разрешённого префикса TEST — 234881024 байта. Сверь размеры с loader/k518-restore.c, запусти tools/check-k518-images с итоговыми system, vendor1-prefix и собранной утилитой checkvintf. Зафиксируй код завершения, SHA-256 и точные входы. Заводской userdata и рабочий /data исключаются из комплекта.

**Нативный порт платформы на Mac.** В выделенном дереве последовательно выполни MacBuild/prepare-aosp с аргументами PORT и AOSP, затем MacBuild/macbuild setup с аргументом AOSP. Примени совместимые патчи выбранного SHA по README, включая binder-host-darwin.patch для этой ревизии. Запускай macbuild graph, dry-run и build с тем же AOSP, переходя далее только после успешной предыдущей команды. dry-run проверяет обе цели Ninja. В проверенной точке нативно работали Rust, ARMv7 std, profman и тест ASan. Полная чистая сборка и упаковка обоих конечных разделов на Mac в лимите 100 ГБ пока не подтверждены. Записывай первый реальный сбой и результат следующей проверки.

## Публикация и очистка

Сохраняй исходники, скрипты, патчи, инструкции и проверяемые результаты в ветке runtime-репозитория через commit, push и PR. Крупные передаваемые образы и воспроизводимые входы публикуй в разрешённом GitHub Release с манифестом SHA-256. Секреты, приватные ключи, userdata и данные торгового приложения исключи. Зафиксируй версии, команды и статусы проверок, включая незавершённые. Прочитай опубликованный commit обратно из GitHub, сравни содержимое. Для выпуска скачай вложения из чистого временного каталога внутри проекта, сверь хеши и повтори assemble/check. После подтверждения восстановимости останови собственные процессы, отмонтируй собственный временный том и удали только созданное в этой задаче временное дерево. Если публикация или проверка сорвалась, сохрани единственную рабочую копию до устранения причины.

Актуальный проектный контекст, включая выбор ветки модуля и результаты контрольных запусков, веди в [docs/codex/CONTEXT.md](../../../docs/codex/CONTEXT.md) этого репозитория.
