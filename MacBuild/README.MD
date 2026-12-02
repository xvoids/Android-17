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
