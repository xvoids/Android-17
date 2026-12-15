# TEST OTA 5 на Linux. Проверка применимости патчей

Нужны Linux x86-64, Python 3.9+, Bash, Git, gh, jq, OpenSSL, shasum, GNU sed, xmllint и доступ к репозиториям из [профиля TEST](test-v5.md). В корне клона Android-17 сначала выполните `tools/test-linux` и [соберите установщик](linux-client.md). В Bash задайте `work` равным абсолютному пути рабочего каталога проверки и экспортируйте `K518_SOURCE_TABLET_CLIENT_DIR` из успешного прогона `linux-client-check --build`.

## Проверка на 30 файлах

```bash
set -euo pipefail
probe=$(mktemp -d "$work/check-overlay.XXXXXXXX")
tree=$probe/tree
time tools/linux-overlay-probe "$work" "$tree" > "$probe/inputs.tsv"
time tools/linux-overlay "$work" "$tree" "$probe/stage"
```

Первая команда скачивает только исходники, затронутые девятью базовыми патчами, MNG и изменением Speex. Каждая ссылка использует точный commit из `default.xml` порта. При недоступности первого зеркала проверяется второе с тем же SHA. Список путей, ревизий и использованных зеркал сохраняется в TSV. Полученного подмножества недостаточно для Soong.

Для наложения на **полное подготовленное дерево** укажите в `tree` путь к свежей рабочей копии нужных ревизий AOSP и пропустите `linux-overlay-probe`. Команда `linux-overlay` изменяет файлы дерева на месте. Не запускайте её поверх другого порта, чужих правок или частично наложенных изменений. Каталог `stage` должен быть новым и находиться за пределами дерева. Копия порта в нём содержит закрытые входы и использует ссылку на проверенные входы в `work`. Не публикуйте эти каталоги.

`linux-overlay` вызывает переносимые части сценариев порта. В отдельной копии он адаптирует BSD sed, чтение JSON и путь к собранному системному JAR для Linux. Сверяются SHA профиля, MNG, установщика, данные релиза и байты JAR. Скрипт накладывает изменения SystemUI и SurfaceFlinger, добавляет Thermal HAL, службы MNG, исходники Guardian и Cutover из UART-PTY-Bridge, HAL Wi-Fi и аудио, внешнюю камеру, изменения TEST v5, видео и ClearKey. Включение всего набора автономных утилит UART из текущего main этими действиями не подтверждается.

## Отдельная компиляция компонентов

Укажите `JDK21` равным каталогу JDK 21, `ANDROID_SDK_ROOT` с Build Tools 35.0.1 и `ANDROID_NDK_ROOT` с NDK r30. Выполняйте в той же оболочке. Применяется публичный SDK 35 с проверкой Git-хеша из исходного рецепта дисплея. Файлы ниже предназначены только для проверки компиляции.

```bash
mkdir "$probe/objects"
cd "$probe/objects"
board=$tree/device/tcn/k518
cc=$ANDROID_NDK_ROOT/toolchains/llvm/prebuilt/linux-x86_64/bin/armv7a-linux-androideabi37-clang
uart=$board/test-uart
flags=(-std=gnu11 -Wall -Wextra -Wpedantic -Werror -I"$uart/include")
time "$cc" "${flags[@]}" "$uart"/src/{guardian,device,keeper_control,local_peer}.c -o qw1-uart-guardian
time "$cc" "${flags[@]}" "$uart"/src/{cutover,device}.c -o qw1-uart-cutover

sha=0cd1f6a94b670e6b61af95a06e71e690ae8e3262
git init -q boring
git -C boring fetch --no-tags --depth=1 https://github.com/msft-mirror-aosp/platform.external.boringssl.git "$sha"
test "$(git -C boring rev-parse FETCH_HEAD)" = "$sha"
git -C boring checkout -q FETCH_HEAD -- src/include
time "$cc" -std=c11 -Iboring/src/include -c "$board/ota5/manager.c" -o ota.o
file qw1-uart-* ota.o

api=1c91b02611ddcf9aba606e01e28b0cdab9c57af1
gh api -H 'Accept: application/vnd.github.raw+json' "repos/msft-mirror-aosp/platform.prebuilts.sdk/git/blobs/$api" > android.jar
test "$(git hash-object android.jar)" = "$api"
mkdir classes
time "$JDK21/bin/javac" --release 11 -cp android.jar -d classes "$probe/stage/port/profile/Fetch.java"
time "$JDK21/bin/java" -cp "$ANDROID_SDK_ROOT/build-tools/35.0.1/lib/d8.jar" com.android.tools.r8.D8 \
    --min-api 35 --lib android.jar --output classes classes/*.class
file classes/classes.dex
sha256sum qw1-uart-* ota.o classes/classes.dex
```

## Результат 15 декабря 2026 года

На 30 исходных файлах загрузка заняла 6,681 с, наложение 16,196 с. Получены ARMv7 PIE Guardian и Cutover, объект ARM для OTA без линковки и DEX 039 для Fetch. D8 предупредил о неподдерживаемом API 35 и рекомендовал API 34 или ниже. Значение профиля оставлено без изменения. Функции на устройстве не проверялись.

Перед сборкой образов требуется отдельная строгая проверка.

```bash
bash "$probe/stage/port/MacBuild/check-source-input-policy" "$tree"
```

В контрольном прогоне она завершилась с кодом 1. Установщик и системный JAR совпали, но в порте остался готовый VNDK 29 APEX. До продолжения нужна сборка VNDK 29 из проверенных исходников, установка её результата в дерево платы и указание независимого файла результата через `K518_SOURCE_VNDK29_APEX`. Сверить файлы повторной строгой проверкой. Не используйте готовый APEX как доказательство сборки. Даже после успешной проверки остаются сборка платформы, упаковка, проверки SELinux, VINTF и файловых систем.
