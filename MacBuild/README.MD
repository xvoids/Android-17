# Android 17 для K518 на macOS ARM64

Для получения четырёх установочных образов принятого релиза на Mac используйте [инструкцию в корне репозитория](../README.md#сборка-установочного-комплекта-одной-командой). Команда `./build.sh --release` собирает комплект из закреплённых компонентов. Замер нативной компиляции 604 заданий описан в [отчёте MacBuild](benchmarks/README.md#итог-холодной-сборки-на-внутреннем-ssd).

Этот каталог хранит порт среды сборки AOSP для Apple Silicon и его ограничения. 11 декабря 2026 года system и vendor были скомпилированы нативно из опубликованного source kit `k518-source-kit-c02-lzma`; после упаковки с принятым MNG r18 офлайн `checkvintf` вернул `COMPATIBLE`, а проверки размеров подтвердили диапазоны K518. Этот проход использовал уже подготовленное дерево источников и не проверяет сборку стандартным скриптом из пустого клона, strict SELinux `neverallow` или загрузку на планшете. См. [отчёт Mac-пакета r18](verification/mng-r18-macos-package-2026-12-11.md).

## Окружение

- Apple Silicon, нативная оболочка arm64, Xcode с macOS SDK, Git, Python 3 и Android Repo.
- Отдельный том APFS с учётом регистра. Используйте абсолютный путь к AOSP без пробелов. Для полного дерева и сборки предусмотрите около 400 ГБ свободного места согласно [требованиям AOSP](https://source.android.com/docs/setup/start/requirements#meet-hardware-requirements).
- Нативный Go 1.25.4 устанавливает `macbuild setup` из официального архива с проверкой SHA‑256. Скрипт использует нативные срезы комплектных Ninja и Kati.
- Патч рассчитан на Soong `91abee29a72f8343802fddb7ee07c1e21016aeb9` и Make `d3cae1847917576cb7f663836caaa7025b2b1856`. Установка проверяет применимость патча перед записью. Применяйте его в отдельном дереве для Mac.

## Подготовка и запуск

Источник K518 и закреплённый манифест для сборки из исходников находятся в [PR №1](https://github.com/xvoids/Android-17/pull/1). Для текущего прогона используйте отдельный клон ветки `source/k518-native-ssd`. Исходный Linux-кандидат закреплён в коммите `b9f514cb27f3462ef521afb388395b764ad61f28`. Если полное дерево уже синхронизировано и содержит правки K518 и Thermal HAL, начните с `setup`.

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

- Подтвердить единый штатный запуск `build-test-macos.sh` из пустого клона: получение последнего совместимого комплекта, компиляция, упаковка, VINTF и очистка должны выполниться без локальных входов за пределами рабочей папки.
- Проверить разрешённость MNG SELinux policy полным компилятором и устранить или документированно разрешить прежние strict `neverallow` findings. Текущая проверка подтверждает типы и контекст, но не эту часть.
- Разобрать предупреждение `checkvintf`: device manifest и kernel release не задают kernel FCM version.
- Отдельно проверить на TEST загрузку, службы MNG, сенсор, Wi-Fi и торговое приложение. В ходе текущего Mac-прохода устройство не прошивалось.

`prepare-aosp` и `macbuild` работают с выделенным деревом и его каталогом `out-macbuild`. Они не вызывают Loader и не обращаются к планшету.

## Rust для Apple Silicon и Android ARMv7

`build-native-rust` определяет требуемую версию Rust из конфигурации выбранного дерева AOSP и выбирает последний опубликованный комплект с полным набором совместимых входов. Начальный компилятор, Cargo и библиотеки для Mac имеют архитектуру ARM64. Скрипт проверяет SHA‑256 архивов и хранит файлы в указанном рабочем каталоге. Для получения архивов из приватного Release требуется gh с доступом к xvoids/Android-17. Установите CMake и Ninja и выберите Xcode с доступным macOS SDK. Текущая конфигурация AOSP выбирает Rust 1.93.1.

```bash
WORK=/Volumes/AOSP/k518-rust
MacBuild/build-native-rust "$WORK" "$AOSP"
MacBuild/build-armv7-rust "$WORK" "$AOSP"
```

Вторая команда использует ARM64-срез Clang `r584948b` из `prebuilts/clang/host/darwin-x86`, библиотеки Android из каталога ресурсов того же Clang в `prebuilts/clang/host/linux-x86` и заголовки и библиотеки Android NDK r27c для API 35. Она проверяет контрольную сумму архива NDK, опубликованную Google. Исполняемые файлы NDK для Linux в сборке не участвуют.

Результат находится в `$WORK/rustc-1.93.1-src/build/aarch64-apple-darwin/stage1`. Там находятся компилятор и оба комплекта стандартных библиотек. Скрипт компилирует исходный модуль `libcfg_if` из дерева K518 и компонует использующую его библиотеку Android с вызовом `std::thread`. В `$WORK/k518-module-check/elf.txt` сохраняются архитектура, динамические зависимости и экспортированные символы. Проверка охватывает компиляцию и компоновку модуля на Mac. Исполнение библиотеки на планшете и сборка образов проверяются отдельно.

Использован открытый коммит Rust `01f6ddf7588f42ae2d7eb0a2f21d44e8e96674cf`. У сборки Google собственные изменения и метаданные Rust. Для нового компилятора пересобираются стандартные библиотеки. В файле `rust-host.patch` находится изменение выбора хостовой библиотеки Soong для ARM64. Его следует применять в отдельном дереве сборки Mac, где установлен новый комплект.

### Инструменты ART и проверка памяти Rust на Mac ARM64

После установки нативного Rust в каталог AOSP `prebuilts/rust-toolchain/darwin/1.93.1` примените `profman-darwin.patch` из корня AOSP с помощью `git apply`. Патч включает хостовые заголовки профилей и отладочные библиотеки ART для Darwin ARM64. В отдельной проверке Soong сформировал правила сборки хостовых `profman`, `profmand` и варианта Rust std с ASan.

Для хостовой проверки памяти выполните `MacBuild/setup-rust-asan "$AOSP"`. Скрипт получает текущий пакет LLVM из официального каталога Homebrew, проверяет его SHA-256 и извлекает только библиотеку ASan во временный каталог сборки; системная установка Homebrew или LLVM для этого не нужна. Затем он выделяет ARM64-срез, настраивает относительный путь загрузки, подписывает библиотеку и запускает проверку памяти с нативным Rust. Проверены получение и ASan runtime LLVM 23.1.7 на macOS 27.2.1; следующая версия также должна пройти проверку перед использованием. Скрипт подключает проверенную библиотеку к правилам Soong для Darwin ARM64. Тест проверяет доступность выделенной памяти и защитной области за ней и завершает запуск с ошибкой при зависании более 15 секунд.

### Компоновка хостовых библиотек с SDK macOS

При компоновке ICU Android LLD из Clang r584948b выдаёт `unknown architecture` при чтении `.tbd` из SDK 27.2. `macbuild` проверяет установленный SDK Xcode, затем доступные SDK Command Line Tools от более новых к старым, и выбирает первый, прошедший пробную компоновку. На этом Mac пробу прошёл SDK 26.1; полный образ с ним ещё не проверен. SDK 15.4 ранее использовался для сборки `libicuuc-host.dylib` для ARM64. При необходимости можно явно выбрать проверяемый SDK:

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

## Прогон K518 на внутреннем SSD

За основу взят Linux-кандидат K518 из коммита b9f514cb27f3462ef521afb388395b764ad61f28. Для локального прогона используется `macbuild-reduced.xml`. В нём сохраняются SHA из полного манифеста. В сокращённый перечень добавлены зависимости Go-workspace (`external/starlark-go`) и плагин `test/app_compat/csuite`, регистрирующий тип `csuite_test`, который используют ART и WindowManager. Soong анализирует эти модули при построении графа даже при сборке system и vendor.

Проверенные инструменты и входы:

- Go 1.25.4, Soong, Ninja и Kati выполняются на macOS ARM64. Kati и Ninja прошли проверку на маленькой программе, собранной и запущенной в ARM64.
- Clang для Darwin — из тега `android-security-17.0.0_r3` проекта `platform/prebuilts/clang/host/darwin-x86`, объект тега `a9d8ea9e160547136d1de95a53a5f9665863384d`, commit `e0a69f3e0420b66f2acb8ad1197af636f0bd2dee`. Цель `cp2a` выбирает `clang-r584948b` (Clang 22.0.1). Частичная выгрузка корневых файлов и этой папки в `prebuilts/clang/host/darwin-x86` проверена запуском компилятора ARM64.
- WebView — commit `04e0e02c9aac0d05b99d2c20c19b74b5b3577728`. Для ARMv7 цель `cp2a` использует `145.0.7632.218/arm/webview.apk` с Git blob `35c7ea359566544997dffe1daf58afcccf8ecb1f`. Частичная выгрузка корневых файлов, `prebuilt/METADATA` и этого APK заняла 140 МиБ. Полный Git-пакет, полученный в эталонной Linux-сборке, занимал около 40 ГиБ.
- Из Linux Clang сохранены файлы той же ревизии `7f0f6b2368ece64291856c2b9dcb909f3c87a8d5`. Частичная выгрузка содержит корневые файлы, `soong/`, `clang-r584948b/{AndroidVersion.txt,NOTICE,lib/clang/,android_libc++/,include/}`, `clang-stable/lib/python3/site-packages/clang/`, `clang-stable/lib/libclang.so` и `clang-3289846/lib64/libncurses.so.5`. Сверены ревизия, плагин Soong и ARM Android runtime. Полноту этой выборки проверяет граф AOSP.

Частичные выгрузки получены новым Git-клоном с `fetch --depth=1 --no-tags --filter=blob:none` по конкретному SHA и `git sparse-checkout set --no-cone` до checkout. Соответствующие проекты исключаются из обычного вызова `repo sync`, чтобы Git не загружал полные наборы хостовых бинарников. Обычная синхронизация заполнила исходный том 64 ГиБ. Том расширен сначала до 84 ГиБ, затем до 100 ГиБ. Незавершённые пакеты остановленных загрузок удалены. Для сравнения с Linux используются только общие выходы Ninja, а синхронизация измеряется отдельно от компиляции.

При повторном прогоне плагин CSuite собрался и Soong перешёл к разрешению зависимостей. Все 28 ошибок этого этапа пришли из проекта `system/software_defined_vehicle/samples`: в сокращённом дереве отсутствуют 7 модулей платформы SDV. В списках установленных файлов проверенных Linux-образов K518 компонентов SDV нет. Проект примеров временно исключался при диагностике. Позднее его вернули в сокращённый манифест вместе с зависимостями, которые потребовались для анализа тестовых модулей SDV.

Типы и defaults `AndroidLintCheckerTestDefaults` и `PASIT-defaults` доступны после добавления закреплённых проектов `tools/lint_checks` и `tools/test/desktop/mobly`. Тестовый `automotive_vsock_proxy` потребовал Cuttlefish, чьи конфигурации затем потребовали namespace Goldfish. В проверенных списках system и vendor K518 прокси отсутствует. Для сокращённого прогона перед запуском Soong переместите `platform_testing/tools/automotive/proxy` за пределы AOSP. Полный манифест сохраняет тестовую инфраструктуру.

В нативном прогоне зарегистрирован `rust_stdlib_prebuilt_host` из Darwin-комплекта Rust. Для проверки использована сверенная копия предыдущей нативной сборки Rust 1.93.1-dev из исходников `01f6ddf7588f42ae2d7eb0a2f21d44e8e96674cf` (LLVM 21.1.8). Она содержит библиотеки `aarch64-apple-darwin` и `armv7-linux-androideabi`. Для воспроизведения см. `build-native-rust` и `build-armv7-rust`; версия Rust на macOS и компилятор в эталонной Linux-сборке могут различаться, поэтому результаты Rust следует интерпретировать отдельно от C/C++.

Для следующего прогона последовательно применены `rust-host.patch`, `darwin-sdk.patch`, `depfile-paths.patch` и `profman-darwin.patch`, задан `MACBUILD_DARWIN_SYSROOT` на SDK 15.4. Тест `system/core/init/test_reboot_fs_integrity` требовал Tradefed и host-side compatibility utility. Его нет в списке установленных файлов образов K518; только для сокращённого прогона его каталог перемещён за пределы AOSP.

Для сокращённого прогона выполните `MacBuild/prepare-k518-test-graph "$AOSP"` перед запуском Soong. Скрипт сохраняет вне дерева только конкретные тесты, для которых нужны отдельные хостовые стенды CMake, Tradefed или Cuttlefish. Исключённые тестовые цели сверены со списками установленных файлов проверенных Linux-образов K518.

В сокращённом прогоне дополнительно вынесены два хостовых теста Tradefed: `BootImageProfileTest` и `PreloadCheck`. Для этого же прогона примените `git -C "$AOSP/tools/apksig" apply "$PORT/MacBuild/apksig-local-signing.patch"`. Патч исключает три опциональные цели удалённой подписи AWS/GCP. Обычная цель `apksigner` и её локальная подпись APK сохранены.

В выбранной версии SDK `sdk_llvm-rs-cc` содержит только Linux-инструмент RenderScript. Чтобы Soong не создавал вариант с отсутствующим файлом, примените `git -C "$AOSP/prebuilts/sdk" apply "$PORT/MacBuild/sdk-renderscript-host.patch"`. Правка касается варианта Darwin ARM64.

Данные часовых поясов 2026f проверены с нативным JDK 21 и ICU 78.3 на Darwin ARM64. Генератор `system/timezone/build` поддерживает macOS: `zic` строится без gettext, а JDK выбирается по хосту. `tzdata`, `tzlookup.xml` и четыре ресурса ICU побайтно совпали с проверенной Linux-сборкой.

Патч локальной подписи для сокращённого графа сохраняет обычные тесты `apksig-test`. Из этой цели исключены тесты удалённых AWS/GCP KMS, которым не хватает SDK в сокращённом дереве.

Хостовые цели CTS/VTS в сокращённом прогоне сохраняют общий `suite-loading-tests`. Примените `git -C "$AOSP/cts" apply "$PORT/MacBuild/cts-host-without-deqp.patch"`, чтобы пакет тестов CTS не требовал dEQP. Отдельная проверка DTBO firmware требует хостовую утилиту `mkdtboimg` из `system/libufdt` и вынесена скриптом подготовки графа. Она отсутствует среди установленных файлов образов K518.

Soong разрешает зависимости всех найденных описаний `Android.bp`, включая тестовые модули, которые отсутствуют в готовых образах K518. Для ошибки вида `depends on undefined module` сопоставьте имя модуля с объявлением в полном дереве той же ревизии. Если проект отсутствует в сокращённом манифесте, выполните `python3 "$PORT/MacBuild/include-pinned-projects.py" "$AOSP" <путь проекта>`. Скрипт проверяет SHA в `default.xml` и добавляет точную ревизию в `macbuild-reduced.xml`. Применяйте этот способ и для транзитивных зависимостей. В частности, `framework-res` требует `dexdeps` из `dalvik`, а хостовый генератор Trusty — `py-jinja` и его зависимость `py-markupsafe`.

Ориентир для планирования диска от 3 декабря 2026 года: рабочий `out` эталонной Linux-сборки занял около 74 ГиБ, из них около 53 ГиБ в `out/soong/.intermediates`. В нативном прогоне на стадии графа оставалось около 27 ГиБ на рабочем томе и 34 ГиБ на физическом SSD. Фактический пик macOS можно установить по ходу компиляции. Сравнение скоростей отдельных выходов допустимо уже после первых совпадений; для времени полной сборки нужны завершённые прогоны.

Для сокращённого прогона примените `git -C "$AOSP/test/vts-testcase/vndk" apply "$PORT/MacBuild/vts-without-abi-golden.patch"`. Это исключает хостовый тест VTS со справочными ABI-дампами, которые занимают около 3,7 ГиБ. Остальные проверки VNDK и проверка совместимости прошивки через `checkvintf` сохраняются.

В сокращённом прогоне примените `git -C "$AOSP/tools/test/desktop/mobly" apply "$PORT/MacBuild/mobly-igt-linux-host.patch"`. На Darwin это отключает хостовый `WrappedIgtTest`, которому нужен Android-вариант IGT с 64-битным исполнением. Остальные модули Mobly остаются доступными.

В сокращённом прогоне `prebuilts/android-emulator` и
`prebuilts/remoteexecution-client` также синхронизируются выборочно.
Возьмите SHA из `macbuild-reduced.xml` и используйте тот же fetch с
фильтром blob, что для Clang. Шаблоны `git sparse-checkout set --no-cone`
для обоих проектов начинаются с `'/*' '!/*/'`. Затем добавьте
`'/trusty-x86_64/'` для эмулятора и `'/live/rewrapper'` для клиента.
На SSD эти выгрузки заняли 305 МиБ и 26 МиБ соответственно. Linux-утилиты
из выборки используются для разрешения имён в глобальном графе тестов.
Полный прогон проверяет, не потребуются ли эти варианты целям K518.

Для Soong на Darwin ARM64 подготовьте `mkfs.erofs` из исходников
`external/erofs-utils` по методике в `experimental/README.md`. Скопируйте
исполняемый Mach-O ARM64 в
`$AOSP/external/erofs-utils/darwin-arm64/mkfs.erofs` и примените
`erofs-darwin-host.patch` в проекте `external/erofs-utils`. Патч
регистрирует только Darwin ARM64-вариант, созданный в этом дереве.
В сокращённом прогоне примените `update-engine-without-erofs-fixtures.patch`
в проекте `system/update_engine`. Этот патч убирает генератор тестовых
образов, который требует Linux-версию `delta_generator`, и ссылки на
эти образы в тестах.

Для глобального графа LLVM-тестов в sparse checkout Linux Clang
добавьте из закреплённого `clang-r584948b` файлы
`bin/{llvm-cxxfilt,llvm-objcopy,llvm-strip,llvm-symbolizer}` и
`lib/x86_64-unknown-linux-gnu/libc++.so`. Старые каталоги
`clang-r547379` и `clang-r563880c` проверяются группой Trusty. В локальной
выборке для обоих содержатся закреплённые `AndroidVersion.txt` и
`NOTICE`. Сборка тестовых виртуальных машин Trusty потребует полных
Linux-комплектов этих версий.

Для генераторов заголовков Cronet примените `javap-darwin-arm64.patch`
в `prebuilts/jdk/jdk21`. ARM64-исполняемый файл из закреплённого JDK
выводит версию 21.0.4. Проверено наличие всех его путей, объявленных в
Soong. В `system/librustutils` примените `libcap-linux-host.patch`:
`libcap` обслуживает Linux capabilities, поэтому его хостовые Rust-варианты
отключены на Darwin. Целевые варианты Android сохранены.

В `prebuilts/build-tools` примените `parser-tools-darwin-arm64.patch`.
Закреплённые Darwin `m4`, `bison` и `flex` уже содержат ARM64-срезы.
Их запуск через `arch -arm64` проверен. Генератор мнемоник i386 в
`external/elfutils/libcpu` создал на Mac и Linux ARM64 одинаковые 515
строк с SHA-256 `eb393be9b17b75d1a8f5301cfb6f652462da3762811304fc75e671cff66c069b`.

После `MacBuild/macbuild setup` и подготовки `mkfs.erofs` команды
для хостовых правок можно выполнить одним вызовом
`MacBuild/apply-k518-host-patches "$AOSP"`. Повторный запуск проверяет
уже применённые патчи, включая native-варианты Java, парсеров и EROFS.
Продолжение прогона использует заголовки StatsD для Darwin bindgen
и отключает хостовый InputFlinger AIDL, которому нужны Linux Binder
и WindowInfo. Целевые варианты Android сохранены.

Для нового дерева с сокращённым набором выполните
`MacBuild/prepare-aosp "$PORT" "$AOSP" --reduced`. Этот режим выполняет
`repo sync` из `macbuild-reduced.xml` и сам получает шесть выборочных
проектов. Проверено создание эффективного манифеста в пустом каталоге
и совпадение закреплённых ревизий с рабочим деревом. Полный повторный
`repo sync` через этот вход ещё предстоит проверить.

Хостовая упаковка Linux binutils для Simpleperf исключена из целевых
вариантов Android. Хостовые вспомогательные модули Binder NDK и аудио
Display Safety с Linux-зависимостями отключены для Darwin. Генераторы
тестов и примеров RenderScript используют Linux-компилятор из SDK и вынесены
скриптом `prepare-k518-test-graph`. Эти правки применяются только к
сокращённому прогону.

`sdv-status-darwin.patch` сохраняет библиотеку статусов SDV и убирает
из Darwin-варианта только преобразования типов Android Binder.
Генератор VSIDL сохраняет Darwin-вариант.
В списках установленных файлов проверенных system и vendor K518
компоненты платформы SDV отсутствуют. Android-варианты патч не меняет.

В Darwin-вариантах gRPC используется сетевой транспорт без Android
Binder NDK. Это задаёт `grpc-darwin-no-binder.patch` в
`external/grpc-grpc`. Android-вариант сохраняет зависимость от Binder.

Перед полным прогоном выполните `MacBuild/setup-rust-asan "$AOSP"`.
Скрипт проверяет AddressSanitizer на нативном ARM64 Rust и принимает
дерево, где уже зарегистрирована библиотека `libmacbuild_asan`, а
изменение Soong ещё не применено. В том числе проверены библиотека из
Homebrew LLVM 22.1.8 и повторное применение хостовых правок.

Хостовые Rust-привязки и обёртки Minijail используют Linux-библиотеки
`libminijail` и `libcap`. `minijail-linux-host.patch` отключает их на Darwin. Генерация
Android-варианта сохраняется для файловой системы TEST.

В сокращённом прогоне Linux-комплект Rust получает только закреплённые
`1.93.1` и ссылки `stable`. Soong этой ревизии выбирает Rust 1.93.1.
Исключение старых версий 1.91.1 и 1.92.0 освободило около 4,4 ГиБ
в рабочем томе. Их Git-объекты в текущем дереве сохранены.

Патчи для тестовых вариантов Binder parcel, StatsD и fake service
manager ограничивают их поддерживаемыми хостами. Целевые варианты K518
продолжают использовать Android Binder и StatsD.

`binder-host-darwin.patch` оставляет тестовые варианты Binder SDK
single-threaded и Trusty mock только на поддерживаемых хостах.

Хостовые `opus_demo` и `libhal_hal` отключены на Darwin патчами
`opus-demo-linux-host.patch` и `security-hal-linux-host.patch`.
Они требуют хостовых вариантов библиотек Opus и Binder, которые
исходный граф включает для Linux. Android-варианты сохранены.

В Darwin ARM64-варианте `avrcp_headers` использует генерируемые
заголовки Chromium через `bluetooth-avrcp-darwin-headers.patch`.
Для Android и Linux glibc сохраняется исходная зависимость от
`libchrome`. Повторная проверка подготовки в пустом каталоге
подтвердила состав манифеста и закреплённые версии всех шести
выборочных выгрузок.

Хостовые `libpalmrejection` и её тест отключены на Darwin через
`palmrejection-linux-host.patch`, поскольку им нужна библиотека
`libchrome`. Патч сохраняет Android-вариант, который использует
InputFlinger устройства.

`zygote-linux-host.patch` ограничивает хостовые библиотеки и тесты
Zygote платформами с Linux capabilities. Процедурный макрос сохраняет
хостовую сборку на macOS. Он используется при компиляции целевого
варианта Android.

`libbpf-linux-host.patch` и `bpftool-linux-host.patch` отключают
Darwin ARM64-варианты Linux-инструментов, которым нужны `libelf` и
Linux BPF API. Цели Android и их зависимости для BPF-загрузчика
K518 сохранены.

`aac-tests-linux-host.patch` оставляет тесты и бенчмарки AAC для
вариантов с `libFraunhoferAAC`. Android-сборка кодека сохраняет
исходные зависимости.

`remoteauth-jni-linux-host.patch` ограничивает хостовые JNI-библиотеку
и тесты RemoteAuth платформами с Binder. Модуль для устройства Android
сохраняет JNI-библиотеку.

`car-parcel-jni-linux-host.patch` ограничивает хостовые варианты
`liblargeparcelablejni` и её теста платформами с Binder и Binder NDK.
Цели Android и Linux сохраняют исходные зависимости.

`audio-utils-binder-linux-host.patch` ограничивает три теста audio_utils
хостами с Binder. `update-engine-headers-darwin.patch` открывает
`libsnapshot_cow` доступ к заголовкам update_engine при сборке на macOS.

`sdv-dice-sample-darwin.patch` исключает из конфигурации macOS
неиспользуемую Rust-зависимость Binder генератора тестовых данных DICE.
Генератор остаётся доступен графу Soong.

`clang-host-resources-darwin.patch` подключает статический Apple ARM64 runtime
из закреплённого Clang для Darwin-зависимостей Soong. Минимальный пример
с ручной линковкой обнаружил целочисленное переполнение во время запуска.

`jvmti-headers-darwin.patch` разрешает Darwin-вариант только модуля
заголовков JVMTI для инструментов покрытия и диагностики, наследующих
ограничение ART. Заголовок проверен нативным Clang на Apple ARM64.

`setup-rust-keychain` загружает из crates.io четыре исходных пакета
для Apple Security и Core Foundation и сверяет SHA-256 по
`rustls-native-certs/Cargo.lock`. `rustls-native-certs-darwin.patch`
включает штатный путь чтения доверенных сертификатов macOS.
Android и Linux сохраняют исходную конфигурацию TLS.

Проверка `rustls-native-certs` отдельным Mach-O ARM64 исполняемым
файлом получила из системных настроек macOS 150 сертификатов без ошибок.

`logd-linux-host.patch` и `aidl-analyzer-linux-host.patch` исключают
из сборки macOS инструменты, которым нужен Binder. Агент logd и
анализатор Android сохраняют свои объявления. Хостовый компилятор AIDL
в обеих конфигурациях доступен.

`nsjail-test-linux-host.patch` исключает из конфигурации macOS проверку
эквивалентности sbox и nsjail, которой нужен Linux-бинарник nsjail.
Патч применяется только к рабочему дереву Mac и оставляет обычные
правила sbox и механизм выбора песочницы без изменений.

`zucchini-linux-host.patch` согласует хостовые варианты Zucchini
с ограничением libchrome в AOSP. Библиотека для устройства и инструменты
обновления на Linux сохраняют штатные зависимости.

`power-supply-bpf-test-linux-host.patch` оставляет тест BPF-фильтра
событий питания на Linux. Генерация BPF для Android сохраняется.

`bluetooth-avrcp-packets-darwin.patch` предоставляет хостовой библиотеке
пакетов AVRCP заголовок с inline-функцией `base::ByteSwap` из libchrome.
Сборка библиотеки для Android сохраняет штатную линковку.

`soong-select-os-default.patch` исправляет порядок веток, которые
`CreateSelectOsToBool` передаёт Blueprint. Blueprint выбирает первое
совпадение. Ветка по умолчанию оказывалась перед явной веткой Darwin,
поэтому Soong пытался собрать нативные привязки AIDL без Binder.

`aics-binder-linux-host.patch` ограничивает хостовой вариант реализации
Bluetooth AICS платформами, поддерживающими `bluetooth_constants-cpp`.
Заголовки AICS и реализация для Android по-прежнему доступны.

`bluetooth-metrics-darwin.patch` исключает из конфигурации macOS
неиспользуемую линковку libchrome в хостовом коде метрик Bluetooth и
его тестовой библиотеке. Реализация для Android сохраняет свои зависимости.

`audioflinger-timing-tests-linux-host.patch` оставляет два теста
синхронизации AudioFlinger на хостах, где есть `libaudioclient_headers`.
Целевые модули Android сохраняют штатную конфигурацию.

`libutils-tests-linux-host.patch` оставляет тесты с libunwindstack на
поддерживаемых хостах. `expresslog-statssocket-linux-host.patch`
ограничивает хостовые библиотеки ExpressLog платформами с libstatssocket.
Оба патча сохраняют целевые варианты Android.

`attention-aidl-linux-host.patch` ограничивает вариант
`libattention_native` хостами с нативными привязками Binder.
Целевая библиотека Android сохраняется.

`gpu-stats-linux-host.patch` ограничивает хостовой вариант статистики GPU
платформами с libstatspull и libstatssocket. Целевой модуль Android сохраняется.

`mediautils-linux-host.patch` ограничивает хостовые библиотеки mediautils
платформами с Binder и libutilscallstack.
`audioroute-alsa-linux-host.patch` оставляет хостовые варианты ALSA на
поддерживаемых платформах. Звуковые модули для Android сохраняются.

`bluetooth-le-audio-darwin.patch` предоставляет заголовки libchrome
мосту C++/Rust на macOS. Набор хостовых заглушек и тесты с libchrome
остаются доступны на Linux. Конфигурация Android сохранена.

Подготовьте `darwin-arm64/fsck.erofs` тем же `make` из исходников
`external/erofs-utils`, что и `mkfs.erofs`. Оба бинарника подключаются
через `erofs-darwin-host.patch`. На Mac проверено создание EROFS и
извлечение контрольного файла с побайтной сверкой.

`clang-host-resources-darwin.patch` также регистрирует нативные
`llvm-objdump`, `llvm-dwarfdump`, `llvm-objcopy`, `llvm-readobj`,
`llvm-strings` и `llvm-symbolizer` из того же закреплённого Clang.
`objdump` и `dwarfdump` проверены на ARMv7 ELF, созданном на Mac.

Диагностический обход Soong показал, что хостовые библиотеки службы
InputFlinger, диспетчера, статистики и их тестов используют Binder или
Android Stats. `inputflinger-service-linux-host.patch` ограничивает эти
варианты поддерживаемыми хостами. Целевые модули ввода Android остаются
в графе.

`mediautils-tests-linux-host.patch` использует общую конфигурацию
тестов mediautils для ограничения Darwin-вариантов, зависящих от
Binder и libmediautils. Тесты на устройстве остаются доступны.

В диагностическом режиме `ALLOW_MISSING_DEPENDENCIES=true` на Mac
получены графы Soong и Kati для `systemimage vendorimage`. Ninja обнаружил
разные пути к хостовому `xsdc`: генератор установил Java-обёртку в
`host/darwin-x86`, а потребитель ожидал `host/darwin-arm64`.
`darwin-common-install-path.patch` согласует установку общих хостовых
модулей и путь запуска на Apple Silicon. Диагностический граф служит
для поиска блокеров и не используется как эталон скорости.

`snapuserd-linux-host.patch` ограничивает хостовые snapuserd, тест и
извлечение образов платформами с Linux device mapper. Код snapuserd для
раннего запуска Android сохраняется.

`bluetooth-private-gatt-linux-host.patch` согласует хостовой вариант
моста GATT с ограничением Rust-реализации этого же модуля.
Обе части по-прежнему собираются для Android.

После согласования каталога хостовых инструментов Ninja нашёл правило
для `xsdc`. Следующая зависимость APEX ожидала правило
`hostTool-mkfs.erofs-deps`, которого нет у нативного
`cc_prebuilt_binary`. `apex-erofs-prebuilt-darwin.patch` привязывает
правила APEX на Apple Silicon непосредственно к установленным
`mkfs.erofs` и `fsck.erofs`.

Обход графа Ninja проследил хостовые файлы aconfig от libinput и
libsensor до `system/etc/aconfig_flags.pb` устройства. Make объединял
метаданные вариантов по имени модуля. `device-aconfig-android-only.patch`
регистрирует флаги, предназначенные для разделов устройства, только из
целевых модулей Android.

`bindgen-clang-darwin.patch` использует каталог LLVM для определения
пути к libclang. На macOS он выбирает ту же закреплённую версию Clang,
что и сборка C/C++. После установки Rust выполните
`MacBuild/setup-rustfmt "$AOSP"`. Скрипт проверяет SHA-256 исходных
архивов версии Rust из конфигурации AOSP и устанавливает только ARM64-форматтер и нужный
ему драйвер. Для прежней версии скрипта проверены контрольные суммы установленных файлов
и запуск `rustfmt --version`.

Диагностический граф для целевых образов проходит генерацию Soong и
Kati. Для штатной упаковки остаются `host_init_verifier` и
`host_apex_verifier`. В исходной конфигурации они исключены для Darwin
через `init_host_defaults` и используют Linux Device Mapper, libcap
или Linux-интерфейсы init. Проверка образов этими инструментами
остаётся обязательной для полного подтверждённого прогона.

`libvintf-darwin-mtime.patch` использует `st_mtimespec` в macOS, чтобы
`checkvintf` считывал время файлов с наносекундной точностью так же,
как при использовании `st_mtim` на Linux.

### Проверка образов на Apple Silicon

`MacBuild/check-images` сверяет длины raw-образов и адреса записи
с таблицей Loader и зафиксированной разметкой TEST. После пересчёта
адресов в Linux LBA он проверяет границы `/data` и заводского
`userdata`. Скрипт извлекает EROFS и ext4 во временный каталог,
выполняет штатную
активацию APEX через `apexd_host.py` из дерева AOSP и запускает нативный
`checkvintf` с конфигурацией ядра TEST 5.10.275. При успехе скрипт печатает
SHA-256 образов. Проверка не требует подключения TEST.

В выходном каталоге Soong нужны нативные `aprotoc` и `checkvintf`.
`fsck.erofs`, `debugfs` и `ext4tar` передаются явными путями.
Задайте `TMPDIR` на томе с учётом регистра и местом под извлечённые
файлы. В образе есть имена, которые различаются только регистром.
Указанные образы используются только как входы проверки.

```bash
TMPDIR="$LOCAL_BUILD_VOLUME" MacBuild/check-images \
    "$AOSP" "$AOSP/out-macbuild" "$SYSTEM_IMG" "$VENDOR_IMG" kernel/config \
    "$FSCK_EROFS" "$DEBUGFS" "$EXT4TAR"
```

Контрольный запуск с ранее принятым комплектом Build 14 Thermal HAL
извлёк 44 APEX, прочитал `apex-info-list.xml` и вернул `INCOMPATIBLE`
при проверке с полным конфигом ядра. Манифест этого комплекта не
указывает версию FCM ядра. Этот результат проверяет, что ошибка
совместимости доходит до вызывающего скрипта. Проверка VINTF
дополняет проверки init и APEX при упаковке.

При прямом запуске цели `vendorimage` из диагностического графа Ninja
прошёл до компиляции `checkpolicy` и `e2fsdroid`. Для `checkpolicy`
патч `checkpolicy-posix-network.patch` переводит работу с IPv4 и IPv6
на POSIX API. Для Darwin `libcutils-fs-config-darwin.patch` включает
исходные правила Android `fs_config` и описывает формат записи Linux
`security.capability` v2 для упаковки ext4. Нативной пробой проверены все
129 длин маски IPv6 и 20-байтовый формат записи capability.

Проверка релиза `k518-a17-clean-linux-candidate` на Mac активировала
44 APEX и вернула `COMPATIBLE` с конфигурацией TEST 5.10.275 из
`kernel/config`. Длины `973078528` и `234881024` байт и обе SHA-256
совпали с релизом. Журнал находится в
`verification/native-vintf-linux-release.log`. Отдельная проба с
четырёхбайтовым файлом показала, что скрипт останавливается на расхождении
длины до распаковки.

`f2fs-darwin-symlink-xattr.patch` использует macOS `setxattr` с
`XATTR_NOFOLLOW` при извлечении символических ссылок. Сборка цели
`vendorimage` подтвердила компиляцию исправленного `fsck/dump.c`.

Третий запуск `vendorimage` остановился на варианте `libselinux` для
Darwin. Он компилировал исходники, которым нужны Linux netlink и
selinuxfs. `libselinux-offline-darwin.patch` оставляет на Darwin
офлайн-разбор контекстов и убирает поиск живой точки монтирования
selinuxfs. Нативный бинарник с этими исходниками успешно прочитал
метку из `file_contexts` и вернул `ENOENT` для отсутствующего пути.

После линковки `libselinux`, `checkfc` и `e2fsdroid` следующей
проблемой стал `mkbootfs`. Патч
`mkbootfs-darwin-devnum.patch` использует ABI macOS для номеров устройств
и читает восьмеричные права в переменную подходящего типа. В сгенерированном
CPIO сверены каталог и символьное устройство с major 1 и minor 3.

`checkseapp-posix-options.patch` передаёт `-c` перед входными файлами.
Darwin `getopt` прекращает разбор опций на первом позиционном аргументе.
Повтор фактической команды с обычными входами vendor и включённой
проверкой coredomain завершился с кодом 0.

При подписи трёх K518 APK обнаружился JDK 21 x86_64 в графе
Soong. `java-home-darwin-arm64.patch` выбирает закреплённый
`darwin-arm64` JDK 21 или 25 на Apple Silicon, сохраняя каталоги
остальных инструментов AOSP. Проверены `os.arch=aarch64` у JDK 21
и подпись K518Defaults, K518StatusBar и K518Settings с нативным
Conscrypt. Предыдущий запуск `vendorimage` использовал Rosetta для
части Java-заданий. Замер 604 выходов относится к заданиям Clang и
Rust, выполненным в выбранном прогоне.

### Проверенный результат vendor

На внутреннем SSD Ninja завершил `vendorimage` из диагностического
графа. Проверка команд этой цели обнаружила 13 команд с JDK ARM64
и ни одной с Intel JDK. Последний запуск с ранее подготовленными
выходами занял 50,5 с. В этом запуске не было выходов из 604 путей
Linux-эталона, поэтому отношение скоростей отсутствует. Замеры и
свободное место на томах сохранены в
`verification/native-vendor-final-pass-timing.jsonl`.

AOSP `vendor.img` содержит 39 014 400 байт ext4. `pack-vendor`
проверил ext4 и дополнил образ нулями до 234 881 024 байт. SHA-256
`vendor1-prefix.img` составляет
`8bd6a5ad56d2ce54ca9812fafe01e44247096c2e5b8ee2df3613b64733f8269e`.
Исходная файловая система в начале образа совпала побайтно. Проверена
метка `u:object_r:mediacodec_exec:s0` на службе OMX.

Нативный `checkvintf` вернул `COMPATIBLE` для этого vendor, system
из Linux-релиза и конфигурации ядра TEST 5.10.275. Журнал находится
в `verification/native-vendor-linux-system-vintf.log`. Сверка дерева
показала одинаковые имена, владельцев, права, типы и xattrs для 116
общих путей. Содержимое различается у 64 общих файлов. Добавочные
пути Linux относятся к `k518-display.odex`, `k518-display.vdex` и их
каталогам. AOSP отключает dexpreopt на Darwin в
`build/make/core/dex_preopt_config.mk`, так как dex2oat там не
поддерживается. Перечень различий сохранён в
`verification/native-vendor-linux-tree-diff.json`.

Проверка установкой на TEST не выполнялась. На момент этой
сборки vendor в графе Mac ещё отсутствовали проверки init и APEX.

### Нативные проверки init и APEX

`libapex-darwin.patch` включает библиотеку формата APEX на Apple
Silicon. Исходник чтения APEX импортирует используемые стандартные
заголовки напрямую. Ninja собрал `libapex.a` из четырёх исходников
для Darwin ARM64. Линковка и запуск `host_apex_verifier` остаются
отдельными проверками.

`init-parser-darwin-uapi.patch` сохраняет номера Linux UAPI при
офлайн-разборе директив `capabilities` и `rlimit` на Mac. Проверены
41 имя capability по заголовку Bionic и 48 вариантов записи rlimit,
а также отклонение неизвестных имён и значений вне диапазона.

`init-verifiers-darwin.patch` включает настоящие
`host_init_verifier` и `host_apex_verifier` на Darwin. Из Darwin-варианта
исключены операции запуска служб, управления живыми cgroups и записи
контекстов в файловую систему Mac. Офлайн-проверка по-прежнему разбирает
команды init, свойства служб и Android-номера UAPI, а валидатор APEX
извлекает образ и проверяет его init-скрипты.

Ninja слинковал оба инструмента как Mach-O ARM64. В каждом проверены
корректный init-скрипт с `NET_BIND_SERVICE` и `rlimit nofile`, код 0,
и тот же скрипт с неизвестной capability, код 1. Для APEX скрипты
помещены внутрь тестовых EROFS-пакетов и извлечены штатным
`deapexer`. Каталог `vendor` из предыдущего прогона прошёл
`host_init_verifier --out_vendor` с кодом 0. Пробный проход
`ninja -n systemimage` по диагностическому графу завершился на
установке `system.img`, запланировав 131074 действия. Сборка и
проверка готового образа проверяются отдельно.

### Первый прогон systemimage

Прямой запуск `systemimage` из диагностического графа на внутреннем
SSD выполнил 13 858 из 131 074 действий за 283,8 с. Он остановился на
отсутствии Darwin-варианта `liberofs` для `apex-ls` и запуске
`text_file_processor.py` через команду `python`. Поминутный журнал
`verification/native-system-first-pass-timing.jsonl` содержит четыре
отсчёта и результат завершения. Совпадающие задания из Linux-выборки
в этом интервале отсутствовали.

`system-prop-python3.patch` выбирает Python 3 для обработчика свойств.
Вспомогательный скрипт успешно обработал настоящий вход
`prop_pre_processing` из графа K518 через штатный Python 3 AOSP.

`liberofs-darwin.patch` включает библиотеку EROFS в Darwin-графе с
набором функций, поддерживаемых macOS. Нативно скомпилированы 33 её
исходника. `apex-ls-darwin.patch` добавляет CoreFoundation для
статической зависимости protobuf и применяет POSIX-копирование
payload с проверкой полного чтения и записи. Чтение EROFS не использует
`O_TRUNC`, который на Mac обнулял даже файл, открытый с `O_RDONLY`.

ARM64-бинарник `apex-ls -Z` прочитал из тестового EROFS APEX три
записи с метками SELinux. SHA-256 тестового APEX до и после совпал.
Поправки проверены повторным применением к закреплённым исходникам.

Второй прямой запуск прошёл оба первоначальных препятствия и
выполнил ещё 5 440 действий за 93,8 с. Он остановился на линковке
`ipc_plugin` Perfetto. При статической линковке `libprotoc` Darwin
требуется CoreFoundation. `perfetto-protoc-darwin-framework.patch`
добавляет этот фреймворк в генератор и в три производных модуля.
Нативный `ipc_plugin` с исправлением сгенерировал `.ipc.cc` и
`.ipc.h` из штатного `consumer_port.proto`. Поминутный журнал
второго запуска сохранён в
`verification/native-system-second-pass-timing.jsonl`.

Третий запуск `systemimage` выполнил 13 718 действий за 156,5 с.
Девять задач генерации заголовков libchrome завершились до обработки
файлов, поскольку `env` не нашёл команду `python`. Патч
`libchrome-include-python3.patch` явно выбирает Python 3 в генераторе.
На macOS закреплённый Python AOSP обработал штатный
`base/component_export.h`.

Поминутные замеры сохранены в
`verification/native-system-third-pass-timing.jsonl`. Через одну
минуту с Linux совпали 5 выходов, через две минуты — 307. К моменту
остановки совпали 382 выхода, медиана отношения длительностей
отдельных операций Linux к macOS составила 2,549. Полное время
`systemimage` этим прогоном не измерено.

В четвёртом запуске Soong успешно сгенерировал и объединил все девять
групп заголовков libchrome. После 11 092 действий за 259,9 с новый
сбой возник в `expresscatalog-codegen`. Генератор печатал хеш
`int64_t` через `%ld`; Darwin ARM64 определяет этот тип как
`long long`. Патч `expresscatalog-prid64.patch` использует
`PRId64` и сохраняет суффикс `l` Java-литерала. Штатная команда
компиляции Ninja для этого исходника прошла с прежними проверками
форматов и `-Werror`.

Поминутный журнал — `verification/native-system-fourth-pass-timing.jsonl`.
Прогон не добавил новых выходов в выборку из 604 эталонных операций
Linux. Медиана 2,549 относится к 382 совпадениям предыдущего запуска.

В пятом запуске повторная компиляция `codegen_java.cpp` в графе
прошла с `PRId64`. Сборка выполнила 7 464 действия за 224,7 с.
Следующее препятствие — Darwin-вариант `libinput` для штатного
`validatekeymaps`: Soong не нашёл Darwin-варианты Binder, NDK
Binder и двух зависимых AIDL-библиотек. К моменту остановки на
внутреннем SSD оставалось 8 284 246 016 байт.

Журнал `verification/native-system-fifth-pass-timing.jsonl` содержит
три поминутные выборки и итог прогона. Из 604 выходов Linux-эталона
к 382 ранее сопоставленным выходам новые не добавились.

Для Darwin \`validatekeymaps\` использует \`libinput_keymap_host\`.
Она компилирует те же парсеры AOSP для \`.kl\`, \`.kcm\`, \`.idc\`
и файлов виртуальных клавиш. Общие значения флагов, светодиодов
и типов сенсоров вынесены в заголовок без Binder. В библиотеке
для проверки файлов исключены генерация событий и сериализация
Parcel. Linux и Android используют прежний вариант \`libinput\`.

Патчи \`keymap-parser-darwin.patch\` и \`validatekeymaps-darwin.patch\`
применены к чистым закреплённым исходникам. Бинарник ARM64 с
исходным \`Main.cpp\` скомпилирован вне Ninja его же Clang и
библиотеками из этого дерева, принял штатные \`.kl\`, \`.kcm\`
и \`.idc\` из \`frameworks/base/data/keyboards\` и отклонил испорченный
\`.kl\` с неизвестным ключевым словом. Интеграционный запуск
\`validate_framework_keymaps\` из графа сборки остаётся отдельной
проверкой.

Во время перегенерации графа Soong свободное место внутри
case-sensitive APFS и вместимость физического SSD проверяются
отдельно. При 101 ГиБ занятых внутри тома sparsebundle занимал
около 111 ГиБ на SSD. `hdiutil compact` после отмонтирования
освободил только 4,8 МБ. Для повторного запуска место вернули
после сверки SHA-256 резервных копий временных образов и диска
остановленной Linux-VM. Проверенные Linux-образы по-прежнему
восстанавливаются из релиза `k518-a17-clean-linux-candidate`.
Рабочий том macOS и граф Ninja остались на внутреннем SSD.

Шестой запуск прошёл 7 830 действий за 140,2 с и остановился на
`libmojo_jni_registration_headers`. Встроенный Python 3.13 в
Darwin-варианте Soong завершился с `TypeError`, когда
`multiprocessing` попытался запустить дочерний интерпретатор.
Патч `libchrome-jni-darwin-python.patch` разбирает файлы
последовательно в Darwin-процессе без `sys.executable`.
Штатный запуск с интерпретатором сохраняет параллельную обработку.

Проверены шесть Java-файлов из Android.bp. Заголовки обоих режимов
совпали побайтно, SHA-256
`1fa2f9187502d8854356154a66d0b27f762551c04578d65f2eb8209669fe9553`.
Поминутный замер — `verification/native-system-sixth-pass-timing.jsonl`.
Проверка раскладок в этом прогоне ещё не выполнилась.

В следующем запуске штатное правило Soong
`libmojo_jni_registration_headers` создало заголовок с указанной
SHA-256. Отдельный запуск того же упакованного генератора через
`arch -arm64` на шести исходниках создал идентичный файл.

Седьмой запуск выполнил 13 440 действий за 471,1 с. Остановку
инициировал контроль свободного места с порогом 5 ГиБ. В
момент остановки на физическом SSD было 4 448 411 648 байт.
Поминутные замеры сохранены в
`verification/native-system-seventh-pass-timing.jsonl`. После
возобновления учитываются завершённые правила Ninja.

Восьмой запуск возобновил сборку после переноса пяти временных
образов проверок Loader. После сверки SHA-256 физических байтов
свободного места стало больше на 3 450 302 464. За 220,8 с
выполнено ещё 6 382 действия. Порог SSD снова остановил сборку
при 5 348 519 936 свободных байтах. Сохранены три поминутные
отметки и итог в `verification/native-system-eighth-pass-timing.jsonl`.

После второй остановки пять крупных кэшей объектов Git AOSP
архивированы с проверкой SHA-256. Рабочие файлы пяти проектов,
их HEAD, деревья HEAD и статус отслеживаемых файлов сохранены.
Метаданные Git и нужные для сравнения статуса небольшие объекты
оставлены локально. Для операций Git, которым понадобятся
архивированные объекты, исходные pack-файлы восстанавливаются
по сохранённым относительным путям и SHA-256. Сборка продолжена
с локальными исходниками и `GIT_NO_LAZY_FETCH=1`.

Удаление больших pack-файлов освободило около 7,8 ГиБ блоков
внутри APFS-тома. Уплотнение sparsebundle вернуло физическому
SSD около 220 МБ. Для оценки доступного места сборки используется
показатель физического контейнера.

В девятом запуске после освобождения блоков APFS достигнуты
581 совпадение из 604 эталонных выходов через 240,8 с.
Из них 199 добавились в этом запуске. Медиана отношения
длительностей Linux/macOS — 2,627 по сопоставленным операциям.
На отметке 301,0 с на физическом SSD оставалось 7 300 030 464
байта. Промежуточный журнал — `verification/native-system-ninth-pass-timing.jsonl`.

Девятый запуск завершился кодом 75 после 19 848 действий за
476,0 с. Защитный порог сработал при 5 306 167 296 свободных
байтах на физическом SSD. Полный поминутный журнал заменил
промежуточный. Для продолжения готовится перенос с образа
sparsebundle на выделенный регистрозависимый том внутреннего APFS
с сохранением абсолютного пути рабочего дерева и журнала Ninja.

Проверена подготовка нового тома на внутреннем SSD под прежним
абсолютным путём сборки. Выделенный прямой том APFSX монтируется,
но для записи в его корень требуются права администратора.
Создан новый разреженный образ с регистрозависимым APFS.
Пользователь сборки создал в нём два разных файла, имена которых
отличаются регистром. Рабочие данные переносятся только после
сверки всей резервной копии и контрольного монтирования для чтения.
NAS используется как промежуточный архив во время переноса.

Пробный перенос небольшого APFS sparsebundle по тому же SMB
выявил отличающиеся временные метки при совпадении содержимого.
Контроль SHA-256 по файлам образа и пробное монтирование копии
для чтения выполняются перед удалением локальных файлов.
`rsync -rni --size-only` проверяет состав и размеры перед
освобождением SSD. `rsync -rc --remove-source-files` удаляет
локальный файл только после сверки его содержимого с архивом.
На пробном образе подтверждены монтирование для чтения,
различие регистра имён и доступность файлов после удаления
локальной копии.

Для переноса полного рабочего тома проверяющий процесс формирует
итоговый журнал SHA-256 по каждому файлу. Перед освобождением
локальных блоков сверяются состав, количество и размер файлов
с завершённым журналом и проверяется монтирование архива только
для чтения. После этого rsync сопоставляет структуру и размеры,
используя уже выполненную побайтовую сверку. Повторный полный
проход по содержимому обеих копий на этом этапе исключён.

Архив исходного рабочего тома проверен полностью. Совпали
SHA-256 всех 14 855 файлов образа общим объёмом 124 535 358 438
байт. Копия смонтирована только для чтения. В ней доступны
журнал Ninja и ранее проверенный `vendor1-prefix.img`;
SHA-256 этого образа совпала с журналом нативной сборки vendor.

После освобождения блоков старого образа внутренний SSD показал
около 119 ГиБ доступного места. Зарегистрированная занятость
исходной файловой системы перед восстановлением составляла
110 353 149 952 байта. Копирование дерева ведётся на
регистрозависимый том внутреннего SSD с сохранением путей,
ссылок, временных меток и расширенных атрибутов. Измерение
скорости Ninja возобновляется после проверки восстановленного
дерева и отключения смонтированной копии на NAS.

Восстановление перенесло 109 395 592 842 байта и 1 413 632
файла через rsync. Журнал и объединённый граф Ninja после
восстановления совпали побайтно с архивом. Размер
`vendor1-prefix.img` — 234 881 024 байта, SHA-256 совпала с
ранее проверенным кандидатом. Хеши хранятся в
`verification/native-work-migration-key-files.sha256`.
Контрольный проход rsync завершён. Его единственная строка
относится к системному атрибуту корня APFS, а журнал, граф Ninja
и vendor повторно сверены по SHA-256.

При сверке корневого каталога rsync отметил `.d........x ./`.
У смонтированного локального тома есть системный атрибут
`com.apple.provenance`, которого нет на архивном томе. Режим
доступа и время изменения каталогов совпали. Атрибут сохраняется.
Исключение относится только к этой строке в отчёте проверки.
Сначала нужно дождаться окончания контрольного прохода и проверить
отсутствие прочих расхождений и ошибок rsync.

Продолжение сборки сохраняет прежний `.ninja_log`.
`benchmarks/time-build.py` в режиме `resume` пишет JSONL
каждую минуту и при выходе Ninja. Замеры содержат число
сопоставленных объектов ARMv7, медиану отношения времени Linux
к времени macOS, прирост новых объектов и место на обоих томах.
Это сравнение одинаковых действий компиляции. Время подготовки,
переноса и проверки файлов учитывается отдельно.

### Возобновление systemimage после переноса

После сверки архивный том размонтирован. Ninja запущен через
`arch -arm64` с 24 заданиями на внутреннем SSD. Запуск 191
выполнил 8 229 действий за 200,8 с. После очередной минуты
сверены 581–582 одинаковых объектов ARMv7, медиана отношения
Linux/macOS составила 2,624–2,627 по накопленной выборке.
[Поминутные замеры](verification/native-system-191-timing.jsonl)

Запуск остановился при линковке `protoc-gen-cppstream`.
Статический `libprotoc` включает код Abseil, использующий
CoreFoundation для локальной зоны времени macOS.
`streaming-proto-darwin-framework.patch` добавляет эту зависимость
в общие настройки генераторов. Целевой Ninja-прогон собрал
`protoc-gen-cppstream` и `protoc-gen-javastream` как Mach-O ARM64.

Запуск 192 прошёл генерацию streaming protobuf и выявил ту же
зависимость в статически слинкованном генераторе Java для gRPC.
`grpc-java-plugin-darwin-framework.patch` добавляет CoreFoundation
в цель `protoc-gen-grpc-java-plugin`. В запуске 193 цель
слинковалась и проверена как Mach-O ARM64.
[Замеры запуска 192](verification/native-system-192-timing.jsonl)

Запуск 193 выполнил 19 302 действия за 490,3 с. Генератор
таблицы имён Cronet вызывал `/usr/bin/env python`. Патч
`cronet-histogram-python3.patch` указывает Python 3 в ветках
stable и tot. Ninja воспроизвёл заголовок stable, SHA-256
`75e16ad5b797a3f2fd88a70ffbc08aaeaac8e934823d1b19d523c026dc8b9136`.

Для Cronet Soong убирает флаг `-msse3` только в варианте
Darwin ARM64. Запуск 195 пересобрал объекты libc++, на которых
остановился запуск 194. В том же варианте Soong применяет
`-dead_strip` и `-fatal_warnings`, убирает ELF-специфичные
аргументы и оставляет PIE по умолчанию Darwin. Прогоны 196 и
197 подтвердили линковку генераторов Perfetto для Cronet.
Генератор protobuf Cronet и `stats-log-api-gen` дополнительно
линкуются с CoreFoundation для функций часового пояса Abseil.
Обе цели слинковались в запуске 197.

Запуск 197 выполнил 16 615 действий за 636,1 с. Порог свободного
места остановил Ninja с кодом обёртки 75. В итоговой выборке
590 общих выходов ARMv7, включая семь новых, медиана Linux/macOS
2,619. [Поминутные замеры](verification/native-system-197-timing.jsonl)

Архив проверки Rust сохранил 33 пути и метаданные AppleDouble.
Проверены права, целостность архива и SHA-256 всех обычных файлов.
Прежний тестовый образ Soong `k518-case.sparseimage` скопирован
целиком, сверён по SHA-256 и смонтирован для контрольного
чтения каталогов `src` и `out`. После удаления его проверенной
локальной копии SSD показывал 8 846 156 КиБ свободного места.
Рабочий том Ninja остался на внутреннем SSD.

Запуск 198 достиг 13 831 действия за 365,9 с и остановился на
пороге свободного места. На шестой минуте совпали все 604
выхода ARMv7 из эталона Linux. Медиана отношения Linux/macOS
2,628 в накопленной выборке. Длительности объектов взяты
из журнала Ninja нескольких последовательных запусков.
[Поминутные замеры](verification/native-system-198-timing.jsonl),
[выборка объектов Mac](benchmarks/native-system-198-armv7-ms.json).

Свободное место вернули удалением четырёх временных копий
`system.img` из опубликованных выпусков Tablet Client 82,
83 и 89. Сначала ZIP скачаны с GitHub на архивный том и
сверены по SHA-256. Каждый образ из архива совпал по размеру
и SHA-256 с локальной копией. До удаления проверено, что
файлы не открыты процессами. Заводские образы и разделы
планшета эта очистка не затрагивает.

В запуске 199 прямой Ninja получил ошибку `gen_build_prop`
из-за отсутствующей `OUT_DIR`. С тем же абсолютным `OUT_DIR`,
который использовал Soong, успешно собран `system_ext/build.prop`.
Следующий прогон использует эту переменную.
[Поминутные замеры запуска 199](verification/native-system-199-timing.jsonl).

Для Darwin `boot-profiles-darwin.patch` включает `dex_bootjars`
в пакеты generic system целевого `aosp_arm`. Soong уже
генерировал оба профиля с помощью `profman`. Make раньше
полагался на зависимость через dex2oat. В запуске 202 Make
включил `etc/boot-image.prof` и `etc/boot-image.bprof` в список
файлов. Штатный `file_list_diff` прошёл, список исключений
проверки не менялся.

Запуск 202 прошёл сверку файлов system с обоими профилями и
остановился у порога 5 ГиБ. [Поминутные замеры](verification/native-system-202-timing.jsonl)
При возобновлении 203 каталог сборки остался на внутреннем SSD.
Старые кеши Go и экспериментальные host prebuilts вынесены в
архив. Проверены SHA-256 архива и содержимое 20 328 путей.

### Подготовка модулей Wi-Fi на Apple Silicon

Для отдельной пробы скачан `linux-source.tar.zst` из GitHub
через `tools/fetch --kernel-source`. Совпали SHA-256 всех
частей и итогового архива. Проверка выполнялась нативно на Mac
с отдельным рабочим томом на NAS, вне измеряемой сборки AOSP
на внутреннем SSD.

`olddefconfig` и `modules_prepare` прошли с Clang для
host и `arm-none-eabi-gcc` 16.2.0 для ARM. Для хостовых
инструментов переданы UAPI ARM, сгенерированные заголовки
UAPI и `elf.h` из закреплённого проекта AOSP elfutils.
Проба сохранила отключённые плагины GCC и защиту стека на
задачу в соответствии с их состоянием в исходном конфиге.
`kernel-file2alias-darwin.patch` устраняет конфликт имён
типа UUID с SDK macOS в хостовом modpost.

`modules_prepare` не создаёт нужный для `CONFIG_MODVERSIONS`
файл `Module.symvers`. Перед упаковкой нужно собрать таблицу
CRC и сверить привязку Wi-Fi-модулей к используемому ядру
TEST. Исходная проверенная сборка ядра использовала GCC 12.2,
поэтому проба с GCC 16.2 пока подтверждает подготовку
инструментов и заголовков.

Запуски 203 и 204 продолжили сборку до остановки у порога SSD.
[Замеры запуска 203](verification/native-system-203-timing.jsonl),
[замеры запуска 204](verification/native-system-204-timing.jsonl).

Внутренний SSD освободили после сверки 13 старых system-образов
и чтений TEST. Их содержимое свелось к восьми SHA-256. Шесть
уникальных образов перенесены в архив, два сопоставлены с
опубликованными ZIP. Каждая копия перечитана перед удалением
локального дубликата. После очистки измерено 18 177 896 КиБ
свободного места. Журнал восстановления хранится в
`native-old-tablet-systems.u6ZI4Vjq/retired-system-images.jsonl`
на томе резервных копий. [Хеш журнала и образов](verification/native-old-tablet-system-archive.sha256)

Для проверки модулей Wi-Fi из system Linux-кандидата только
для чтения извлечены пять секций `__versions`. Проверены 280
записей для 224 разных символов. Во всех пяти модулях
`module_layout` равен `0x892b59e7`. Эталон служит для сверки
CRC собранных модулей. [Эталон CRC](verification/linux-radio-module-crcs.tsv)

Нативный Kbuild собрал `vmlinux` и `vmlinux.symvers`.
173 символа ядра, импортируемых модулями Wi-Fi, совпали с
эталоном по CRC. Остальные импорты предоставляют сами модули
rtw88. Контрольная сумма таблицы экспортируемых символов
сохранена в [журнале](verification/native-radio-kernel-exports.sha256).

Пять модулей собраны из rtw88
`f1dd7c3a5b87478ab23c3dbb1f8f0d6b82f3f71c` с
`radio/kernel-5.10.patch`. Для этого шага Kbuild использовал
`vmlinux.symvers` как таблицу встроенных экспортов.
В новых модулях 279 записей CRC. Все совпали с Linux и
таблицей экспортов, включая `module_layout`.
`rtw_core` больше не импортирует `__aeabi_uidivmod`,
что подтверждено разбором неопределённых ELF-символов.
`vermagic`, зависимости, лицензии, имена микропрограмм и
псевдонимы устройств совпали с Linux.
[CRC нативных модулей](verification/native-radio-module-crcs.tsv),
[SHA-256 модулей и микропрограммы](verification/native-radio-modules.sha256).

Повторение использует закреплённый архив ядра, конфигурацию
`kernel/config`, нативные инструменты AOSP и следующие шаги.
`OUT` — новый каталог объектов ядра, `SRC` — распакованные
исходники, `RTW` — чистый клон rtw88 на указанном коммите.

```bash
cp "$PORT/kernel/config" "$OUT/.config"
git -C "$SRC" apply "$PORT/MacBuild/kernel-file2alias-darwin.patch"
mkdir -p "$OUT/host-include"
cp "$AOSP/external/elfutils/libelf/elf.h" "$OUT/host-include/"
"$SRC/scripts/config" --file "$OUT/.config" --disable GCC_PLUGINS --disable STACKPROTECTOR_PER_TASK

build_kernel() {
    /usr/bin/arch -arm64 "$AOSP/prebuilts/build-tools/darwin-x86/bin/make" \
      -C "$SRC" O="$OUT" ARCH=arm CROSS_COMPILE=/opt/homebrew/bin/arm-none-eabi- \
      HOSTCC=/usr/bin/clang HOSTCXX=/usr/bin/clang++ CC=/opt/homebrew/bin/arm-none-eabi-gcc \
      HOSTCFLAGS="-I$SRC/arch/arm/include/uapi -I$OUT/arch/arm/include/generated/uapi -I$OUT/host-include" "$@"
}
build_kernel olddefconfig
build_kernel -j4 modules_prepare
build_kernel -j4 vmlinux
cp "$OUT/vmlinux.symvers" "$OUT/Module.symvers"
git -C "$RTW" apply "$PORT/radio/kernel-5.10.patch"
printf '%s\n' 'obj-m := rtw_core.o rtw_8723d.o rtw_8723x.o rtw_sdio.o rtw_8723ds.o' >> "$RTW/Makefile"
build_kernel -j4 M="$RTW" modules
```

Эта проверка подтверждает статическую совместимость модулей.
Загрузка драйвера на физическом TEST в неё не входит.

Запуск 205 выполнил 26 065 действий за 782,0 с. Проверка
политики APEX на Mac искала `libsepolwrap.so`, хотя Soong
вложил нативную `libsepolwrap.dylib`. Патч
`sepolwrap-darwin-library.patch` выбирает имя библиотечного
файла по хостовой платформе. Для `com.android.runtime` повторно
прошли проверки linkerconfig, SELinux и `host_apex_verifier`.
[Журнал проверок APEX](verification/native-apex-sepolicy-library.log),
[поминутные замеры запуска 205](verification/native-system-205-timing.jsonl).

Запуск 206 выполнил 14 426 действий за 568 с и остановился
по лимиту свободного места. Сжатие sparsebundle на внутреннем
SSD вернуло около 0,23 ГиБ по числу занятых блоков.
Граф и журнал Ninja, а также контрольный список Wi-Fi после
повторного монтирования совпали по SHA-256.
[Поминутные замеры запуска 206](verification/native-system-206-timing.jsonl)

Для запуска 207 задан временный порог 4 ГиБ. Стандартные
5 ГиБ в скрипте не изменены. Ninja остаётся на внутреннем SSD.

## Эталон текущего TEST от 4 декабря 2026 года

При обычной загрузке Android на TEST работает ядро 5.10.275-k518-ro №17 с SELinux Enforcing. Контрольные суммы получены чтением фиксированных диапазонов по USB ADB. Данные пользователя в чтение не входят.

| Диапазон | МиБ | SHA-256 считанных байтов |
|---|---:|---|
| system | 928 | `79d70bcf3601161462f4d7ec10870a63ccade21e414e81bfb75701da15965494` |
| vendor1, начало | 224 | `a0e465dbbfff2d1c61b49e0367ec29e9bc913e63a5e68a555b6260042cb71e9c` |
| boot | 32 | `9a07b853993a3110fc295bb1460e4e8ed99c2ca5c206308ede6979c69e7e1077` |
| resource | 16 | `31364022c5c00f7930cdb01c10bdb19e6256b621ec46dff9fa5f6685da7d39e0` |

`system` побайтно совпадает с кандидатом [Android17_MNG r6](https://github.com/xvoids/Android-17/releases/tag/k518-a17-mng-r6-test). Воспроизведение текущего стенда и перевод MNG в общий релиз имеют разный статус. В общий релиз MNG войдёт после завершения разработки и приёмки. Текущий рецепт r6 начинает с образа r5.

Для нативной сборки описания платы на Apple Silicon из каталога с одним скачанным скриптом выполните `./build-test-board-macos.sh --color`. Требуются Git, доступ gh к репозиторию, Clang, Python 3 и DTC 1.8.1. Скрипт компилирует правку MPP, применяет настройку RGA и упаковывает компонент second.bin. Эталонные байты базового DTB и заставок входят в закреплённый клон. SHA-256 итогового second.bin совпал с компонентом активного boot. Этот файл предназначен для сборщика boot.

Архив исходников ядра №16 из assets.sha256 и kernel/config совпали с входами исправления HEVC в ядре №17. Правка сохранена в kernel/build17-hevc-pps.patch. Её применение к архивному mpp_rkvdec.c побайтно воспроизводит исправленный исходник. SHA-256 активного zImage — `fb26f2b7071eb084bb43a76670b08d8dacbcffe533d0b952f2f984c1b31bf551`. Полная пересборка ядра №17 и текущего system цепочкой на macOS остаётся непроверенной.

### Нативное ядро №17 и Wi-Fi

На Apple Silicon собран ARM zImage ядра 5.10.275-k518-ro №17 с правкой HEVC. Хостовые инструменты работали в arm64. Использованы arm-none-eabi-gcc 16.2.0, GNU Make из закреплённого AOSP и macOS Clang. Сценарий MacBuild/build-test-boot предназначен для временного клона, пустого рабочего каталога на регистрозависимой файловой системе и отдельного нового каталога результата. Он скачивает архив исходников ядра, компилирует ядро и пять модулей, проверяет их версии символов и собирает boot с ресурсом TEST. Требуются также dtc 1.8.1, fdtoverlay, fdtput, zstd, lz4, xz, Python 3 и доступ GitHub CLI к релизу.

Основной скрипт получает актуальные нативные ARM GCC, Zig, DTC, CMake, Ninja, pkgconf и их зависимости через `MacBuild/fetch-macos-toolchains` в рабочий каталог, проверяет суммы пакетов и не устанавливает их в систему. На проверенном комплекте GCC 16.2.0 повторно собраны boot и модули Wi‑Fi; их контрольные суммы совпали с предыдущей сборкой. Полученный отдельно Zig 0.17.1 собрал `init` побайтно как в принятом boot. Отчёты и журнал находятся в `MacBuild/benchmarks/isolated-arm-gcc-macos-2026-12-04.md`, `MacBuild/benchmarks/zig-init-reproducibility-2026-12-04.md`, `MacBuild/benchmarks/native-host-tools-2026-12-04.md` и `MacBuild/verification/isolated-arm-gcc-boot.log`. Другие хостовые инструменты пока остаются предварительными требованиями.

В контрольной сборке совпали 279 CRC импортированных символов Wi-Fi с Linux-эталоном и с экспортами этой сборки. Изменения конфигурации Kconfig касались обнаружения другого GCC, binutils и их возможностей линковки. Компонент ramdisk пока взят из исходного комплекта TEST. Упаковщик воспроизвёл нормализованный исходный boot при подстановке исходного ядра. С нативно скомпилированным ядром получен другой boot. Эта проверка выполнена на файлах. Остаются проверка загрузки на устройстве и полный нативный цикл system и vendor для текущего TEST.

Второй нативный прогон ядра и Wi-Fi выполнен из отдельного чистого клона со скачиванием архива ядра и исходников драйвера. SHA-256 boot.img совпала в двух каталогах: `e2173aa0ffd2adc6d89c1418490e0ae3463e09d9c95f5132c0835ea9548e3cd5`. Для внешних модулей rtw88 канонизирован путь исходников, который GCC записывал в диагностику драйвера. После перекомпиляции побайтно совпали все пять .ko и микропрограмма. Проверка 279 CRC прошла в обоих каталогах.

Параметр `--test-r6` у MacBuild/prepare-aosp применяет исходники менеджера, bootlog, регистрации в SystemServer, изменения LatinIME и сборку init из ревизии r6. Общий профиль K518 и испытательный профиль разделены до приёмки MNG. Для macOS prepare-aosp загружает Repo v2.58 в свой временный каталог, сверяет загрузчик по SHA-256 и ревизию после init. Применение изменений проверено на исходных файлах трёх закреплённых AOSP-проектов. Хостовая проверка bootlog прошла при двух заполнениях кольца, смене boot ID и принудительной остановке. Для полного образа ещё нужны профили и подписанные компоненты r6, проверка политики и полная сборка целей образов.

В профиле TEST сохранены шесть XML-конфигураций медиакодеков и профилей камеры из /vendor/etc установленной прошивки, а также ueventd.rc с доступом mediacodec к mpp_service и rga. Это настройки для упаковки vendor. Требуется отдельная сверка библиотек OMX и MPP и проверка кодирования после сборки.

MacBuild/build-image-tools собирает на Apple Silicon ext4tar, overlay-tar, инструменты e2fsprogs и EROFS из закреплённых деревьев AOSP с установленными Homebrew libarchive и LZ4. Утилиты помещаются в bin указанного рабочего каталога. На контрольном ext4 прошёл перенос файла через PAX в EROFS, извлечение и побайтовая сверка. Нативный pack-vendor проверил ext4 и дополнил образ ровно до 234881024 байт.

### Раздел resource

`MacBuild/build-test-resource NEW_RESOURCE_IMG` собирает отдельный 16-МиБ раздел загрузчика на Mac из текстового DTS и двух BMP из board/resource. Текстовое дерево восстановлено DTC из установленного DTB, изображения являются исходными графическими ресурсами для упаковки RSCE v0. С DTC 1.8.1 и boot CPU 0 результат совпал со всеми 16777216 байтами раздела TEST, SHA-256 `31364022c5c00f7930cdb01c10bdb19e6256b621ec46dff9fa5f6685da7d39e0`. Комплектный раздел resource отличается по составу от ресурса внутри boot.

### Включение готового Android17_MNG в общий выпуск

Эталон для нативной сборки от 4 декабря — содержимое TEST, включая MNG r6. На эту дату GitHub помечает r7 и r8 как предварительные выпуски. Профиль сборки закрепляет входы по SHA. После завершения MNG обновите закреплённую ревизию до принятой, перенесите её исходники, конфигурацию и политику в этот профиль и соберите общий комплект K518. Перед публикацией сверьте VINTF, размеры разделов и работу MNG на TEST при SELinux Enforcing. В описании общего выпуска укажите ревизию MNG, результаты проверки и SHA-256 образов.

Цель `MacBuild/macbuild test-images /абсолютный/путь/к/AOSP` запрашивает у Soong образы system и vendor вместе с checkvintf, aprotoc и simg2img для последующей проверки и упаковки. Цель требует предварительной подготовки дерева и инструментов.

В исходный профиль TEST r6 входят девять файлов доверия MNG. Это публичные ключи, привязки установщиков и отпечаток подписанта. Их SHA-256 сверены с установленным system. Настройки из /data для сборки не требуются. Патч system/netd для двух служб даёт тот же netd.rc, что на TEST.

`MacBuild/pack-test-kit AOSP PRODUCT_OUT BOOT_OUTPUT KERNEL_CONFIG IMAGE_TOOLS_BIN NEW_KIT` упаковывает выходы нативного компилятора. Проверяет VINTF, границы system и vendor1, наличие компонентов MNG r6 и суммы файлов доверия, сохраняет протокол и комплект Loader с SHA-256. Проверка на заведомо неполном system завершилась ошибкой до публикации каталога комплекта. Сквозная проверка ожидает полные выходы Soong.

### Ранняя загрузка TEST

`MacBuild/build-test-ramdisk PREPARED_KERNEL NEW_RAMDISK AOSP` собирает статический ARMv7 PID 1 нативным Zig 0.17.1 на Mac. Исходник PID 1 восстановлен из версии с аудио и правки Goodix для TEST. В дереве ядра собираются Goodix, драйвер кодека ES8323 с управлением усилителем и драйвер аудиоплаты K518. Вместе с пятью модулями Wi-Fi они входят в новый ramdisk. Права, владельцы и номера устройств всех 22 записей сохранены. Упаковщик строит CPIO по явному описанию из board/ramdisk/layout.json. Свойства платы, список предзагружаемых классов, настройки init, публичный ключ ADB и данные пустой ext4 берутся из board/ramdisk/files. Библиотека HWC используется та же, что в графической конфигурации K518. JAR ранней загрузки собирается javac и D8 из отдельного Java-исходника с проверкой SHA-256 по TEST. Служба в работающем Android использует версию из vendor/framework, которая учитывает выбранную пользователем яркость.

При сравнении с модулями принятой прошивки совпали vermagic и все 110 импортируемых версий символов трёх драйверов (50 Goodix, 47 ES8323, 13 аудиоплаты). На Mac проверено извлечение нового ramdisk из 32-МиБ boot. Новый статический PID 1 использует musl. Его запуск на физическом TEST ещё не проверен.

При каждом чистом запуске сборка выбирает самый недавно опубликованный выпуск установщика Tablet Client для канала Android 17 API 37 в GitHub Releases проекта xvoids/Tablet_client. Для стенда учитываются опубликованные prerelease этого канала. Проверяются SHA-256 файлов, подпись манифеста доверенным ключом TEST и хеш каждого из четырёх вложений. Служба `qw1-tablet-boot` собирается из исходников соответствующего тега, а в `system_ext/bin/qw1-tablet-setup` попадает исполняемый установщик выбранного выпуска. После извлечения образа сборка сверяет его байты с хешем выпуска. Тег, время публикации, коммит и SHA-256 сохраняются в `reports/tablet-package.json` комплекта. Ошибка проверки останавливает сборку. Доверенный ключ меняется отдельно при согласованной ротации.

### Static links and scratch lifetime in a full TEST build

On a Darwin host, Soong gives C/C++ linkers a GNU thin archive for source-built
static libraries containing object inputs. This applies to Android target and
Darwin host variants. The separate public output remains self-contained when an
SDK, distribution or other consumer requests it. Prebuilt archives, libraries
with embedded prebuilt members, version-injected libraries, Rust rlibs and the
firmware kit retain their native portable formats. Keep object inputs until the
last link. The standalone script checks thin archive headers for both host and
device before packaging.

After boot and radio verification the standalone script preserves their outputs
and a checked copy of the kernel configuration, then releases the kernel tree.
The Go and libarchive downloads are released after extraction and the private
NDK ZIP after sysroot extraction. The Rust workspace is released after compiler
installation and tool checks. At exit the script preserves diagnostics, detaches
its private APFS volume and removes its sparsebundle and caches. A successful
run leaves the verified installation kit and build.log in its result directory.
