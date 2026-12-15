# Контроль TEST MNG OTA 5 на Linux x86-64

Это отдельные стадии проверки и сборки. Полный выпуск требует также system, vendor1, SELinux и VINTF для этой же пары. Старые tools/assemble и build.sh --source из порта собирают другой профиль. Их образы нельзя добавлять к результату этого запуска.

Выполняйте из корня чистого клона на регистрозависимой файловой системе. Нужны Bash, авторизованные gh и Git для четырёх репозиториев, GNU coreutils, Perl shasum, Git, curl, OpenSSL, libxml2-utils, Python 3, zstd, tar, gzip, unzip и компилятор C. Для загрузочной части установите gcc-arm-linux-gnueabihf, libc6-dev-armhf-cross, binutils-arm-linux-gnueabihf, make, flex, bison, m4, bc, libelf-dev, libssl-dev, cpio, lz4, kmod, device-tree-compiler, patch и JDK 21. Не используйте ранее распакованную прошивку. Укажите новый приватный каталог без пробелов вне Git.

```bash
set -eo pipefail
umask 077
work="$HOME/k518-control-v5"
tools/test-linux "$work"
tools/linux-check-platform "$work"
JOBS=4 tools/test-linux-boot "$work"
```

Первая стадия проверяет актуальность пары порта и MNG, подпись моста и входы, применяет патчи ядра и проверяет неизменность block/partitions/core.c. Вторая читает 40 частей с GitHub потоком. Она не монтирует DMG. Третья сохраняет объекты в out, включает проверенный recovery из профиля и собирает загрузочные компоненты в boot-subset. При прерывании Kbuild повторите только третью команду на том же пути. Отчёты сохраняются в reports. Весь рабочий каталог содержит приватные данные.

Для сравнения с прежним Linux-прогоном см. [b9f514c](https://github.com/xvoids/Android-17/releases/tag/k518-a17-clean-linux-candidate). Продолжительность 11:25:13 и COMPATIBLE относятся к прежнему профилю. Порт 9a183fe8 указывает ориентир 400 ГБ для полного Linux AOSP и использует loop и mount namespace для упаковки. Порог 120 ГиБ относится к macOS.

## Границы записи TEST

Сектор равен 512 байтам. Для четырёх записей loader/k518-restore.c к LBA Loader прибавляется 8192. По geometry.h и include/linux/k518_test_data.h диапазоны Linux полуоткрытые.

|Образ|Начало|Конец|Байты|
|---|---:|---:|---:|
|resource|40960|73728|16777216|
|boot|122880|188416|33554432|
|recovery из профиля|188416|253952|33554432|
|system|745472|2646016|973078528|
|vendor1-prefix|5562368|6021120|234881024|

Рабочий /data занимает [2646016,4939776), заводской userdata [6041600,30535680). Эти границы проверяются по опубликованной карте. Физическое устройство не опрашивалось. Recovery не включён в автоматическую запись. Не устанавливайте неполный комплект, не используйте его как базу OTA. См. [условия восстановления](test-v5.md) и [ограничения OTA](k518-mng-ota.md).
