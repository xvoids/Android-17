# Android 17 для K518 на macOS ARM64

Этот каталог хранит экспериментальный порт среды сборки AOSP для Apple Silicon. Soong, Kati и Ninja нативно сформировали объединённый граф с целями `systemimage` и `vendorimage` на частичном дереве. Полный `ninja -n` и сборка образов на macOS пока не прошли.

## Окружение

- Apple Silicon, нативная оболочка arm64, Xcode с macOS SDK, Git, Python 3 и Android Repo.
- Отдельный том APFS с учётом регистра. Используйте абсолютный путь к AOSP без пробелов. Для полного дерева и сборки предусмотрите около 400 ГБ свободного места согласно [требованиям AOSP](https://source.android.com/docs/setup/start/requirements#meet-hardware-requirements).
- Нативный Go 1.25.4 устанавливает `macbuild setup` из официального архива с проверкой SHA‑256. Скрипт использует нативные срезы комплектных Ninja и Kati.
- Патч рассчитан на Soong `91abee29a72f8343802fddb7ee07c1e21016aeb9` и Make `d3cae1847917576cb7f663836caaa7025b2b1856`. Установка проверяет применимость патча перед записью. Применяйте его в отдельном дереве для Mac.

## Подготовка и запуск

Источник K518 и закреплённый манифест для сборки из исходников находятся в [PR №1](https://github.com/xvoids/Android-17/pull/1). На момент проверки использовался коммит `b3f32a96d8102e9467f5de8139a469c3413cdc8d`. Передайте `prepare-aosp` отдельный клон этой ревизии. Если полное дерево уже синхронизировано и содержит правки K518 и Thermal HAL, начните с `setup`.

```bash
AOSP=/Volumes/AOSP/android17-k518
PORT=/path/to/Android-17-source-port
mkdir -p "$AOSP"
MacBuild/prepare-aosp "$PORT" "$AOSP"
MacBuild/macbuild setup "$AOSP"
MacBuild/macbuild graph "$AOSP"
MacBuild/macbuild dry-run "$AOSP"
```

Команда `graph` запускает проверки Soong по умолчанию. Для диагностического повторения прогона на SDK 27.2 можно запустить `MACBUILD_SKIP_SOONG_TESTS=1 MacBuild/macbuild graph "$AOSP"`. Результат с этим флагом требует последующего прогона с тестами. Если обе проверки пройдут, команда сборки — `MACBUILD_JOBS=4 MacBuild/macbuild build "$AOSP"`. Выходные файлы находятся в `out-macbuild` внутри дерева AOSP.

## Что ещё требуется для релиза

- Полный граф и его сухой прогон на полном дереве. На частичном дереве текущая проверка останавливается в Kati: у `android-icu4j-tests` отсутствуют зависимости, поэтому Soong не передаёт `LOCAL_SOONG_DEX_JAR`.
- Нативные сборочные комплекты Android Clang/LLVM/LLD и Rust с bindgen, а также проверка Darwin-вариантов утилит AOSP, включая `aapt2`, `aidl`, `simg2img` и `checkvintf`. Добавление SDK 27 в список Soong лишь позволяет пройти проверку версии.
- Подготовка входов базы часовых поясов 2026f. Скрипт `system/timezone/build` в ветке исходной сборки использует Linux-окружение и пока не подключён к MacBuild.
- Упаковка EROFS и ext4, подготовка `vendor1-prefix.img`, проверка VINTF и контроль размеров для TEST. Существующие сценарии используют Linux loop mounts и `unshare`. Системные образы из этого эксперимента пока не квалифицированы для прошивки.

`prepare-aosp` и `macbuild` работают с выделенным деревом и его каталогом `out-macbuild`. Они не вызывают Loader и не обращаются к планшету.

## Rust для Apple Silicon и Android ARMv7

`build-native-rust` собирает Rust 1.93.1-dev и LLVM 21.1.8 из открытого архива Rust. Начальный компилятор, Cargo и библиотеки для Mac имеют архитектуру ARM64. Скрипт проверяет SHA‑256 архивов и хранит файлы в указанном рабочем каталоге. Для получения архивов из приватного Release требуется gh с доступом к xvoids/Android-17. Установите CMake и Ninja и выберите Xcode с доступным macOS SDK.

```bash
WORK=/Volumes/AOSP/k518-rust
MacBuild/build-native-rust "$WORK"
MacBuild/build-armv7-rust "$WORK" "$AOSP"
```

Вторая команда использует ARM64-срез Clang `r584948b` из `prebuilts/clang/host/darwin-x86`, библиотеки Android из каталога ресурсов того же Clang в `prebuilts/clang/host/linux-x86` и заголовки и библиотеки Android NDK r27c для API 35. Она проверяет контрольную сумму архива NDK, опубликованную Google. Исполняемые файлы NDK для Linux в сборке не участвуют.

Результат находится в `$WORK/rustc-1.93.1-src/build/aarch64-apple-darwin/stage1`. Там находятся компилятор и оба комплекта стандартных библиотек. Скрипт компилирует исходный модуль `libcfg_if` из дерева K518 и компонует использующую его библиотеку Android с вызовом `std::thread`. В `$WORK/k518-module-check/elf.txt` сохраняются архитектура, динамические зависимости и экспортированные символы. Проверка охватывает компиляцию и компоновку модуля на Mac. Исполнение библиотеки на планшете и сборка образов проверяются отдельно.

Использован открытый коммит Rust `01f6ddf7588f42ae2d7eb0a2f21d44e8e96674cf`. У сборки Google собственные изменения и метаданные Rust. Для нового компилятора пересобираются стандартные библиотеки. В файле `rust-host.patch` находится изменение выбора хостовой библиотеки Soong для ARM64. Его следует применять в отдельном дереве сборки Mac, где установлен новый комплект.

### Инструменты ART и проверка памяти Rust на Mac ARM64

После установки нативного Rust в каталог AOSP `prebuilts/rust-toolchain/darwin/1.93.1` примените `profman-darwin.patch` из корня AOSP с помощью `git apply`. Патч включает хостовые заголовки профилей и отладочные библиотеки ART для Darwin ARM64. В отдельной проверке Soong сформировал правила сборки хостовых `profman`, `profmand` и варианта Rust std с ASan.

Для хостовой проверки памяти нужен пакет `llvm@22` из Homebrew для Apple Silicon. Проверена версия 22.1.8. Выполните `MacBuild/setup-rust-asan "$AOSP"`. Скрипт извлекает ARM64-срез библиотеки ASan, настраивает относительный путь загрузки, подписывает библиотеку и запускает проверку памяти с нативным Rust. Затем он подключает библиотеку к правилам Soong для Darwin ARM64. Обычно работающая программа читает признак доступности первого байта и признак защищённой области сразу за выделенным блоком. При зависании проверка завершится с ошибкой через 15 секунд.

### Компоновка хостовых библиотек с SDK macOS

При компоновке ICU закреплённый Android LLD из Clang r584948b выдаёт `unknown architecture` при чтении `libSystem.tbd` из SDK 27.2. На этом Mac установлена также версия SDK 15.4, с которой тот же LLD собрал `libicuuc-host.dylib` для ARM64. Чтобы выбрать её в отдельном дереве сборки Mac, примените `darwin-sdk.patch` из корня AOSP с помощью `git apply` и перед запуском Soong задайте переменную в своей оболочке.

```bash
export MACBUILD_DARWIN_SYSROOT=/Library/Developer/CommandLineTools/SDKs/MacOSX15.4.sdk
test -r "$MACBUILD_DARWIN_SYSROOT/usr/lib/libSystem.tbd"
```

Переменная задаёт sysroot хостового компилятора C/C++ и линкера. Для инструментов Xcode Soong использует выбранный в системе комплект разработчика.

При абсолютном `OUT_DIR` примените также `depfile-paths.patch` из корня AOSP. Он позволяет проверке входов Rust сопоставить абсолютное и относительное имя одного сгенерированного файла. На Mac отдельно проверены разрешённый вход и отклонение незаявленного входа с тем же именем в другом каталоге.

Для проверки собранного `profman` создайте небольшой профиль и прочитайте его той же утилитой. На тестовой сборке с SDK 15.4 получен файл размером 3929 байт. При чтении утилита вывела `ProfileInfo [015]` и запись для `base.apk`.

```bash
profman="$AOSP/out-macbuild/host/darwin-arm64/bin/profman"
profile_dir=$(mktemp -d)
arch -arm64 "$profman" --generate-test-profile="$profile_dir/test.prof" \
    --generate-test-profile-num-dex=1 --generate-test-profile-class-percentage=1 \
    --generate-test-profile-method-percentage=1 --generate-test-profile-seed=42
arch -arm64 "$profman" --dump-only --profile-file="$profile_dir/test.prof"
```
