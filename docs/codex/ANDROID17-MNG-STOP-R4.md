# K518 Android17_MNG, диагностический system r4

Этот образ предназначен для испытаний на TCN K518-C-V1.7. Он включает исправление команды «Остановить» после аварии контроллера. При свободной блокировке обработчик отзывает разрешение следующего автозапуска и передаёт вызывающей стороне результат остановки текущего сеанса. Владелец занятой блокировки обрабатывает запрос штатным способом. Подробности и результат испытания с отказом контроллера приведены в [протоколе](ANDROID17-MNG-INSTALLER-R3.md#остановка-после-отказа-supervisor).

Исходный образ — [тестовый r3](https://github.com/xvoids/Android-17/releases/tag/k518-a17-mng-installer-data-r3-test). Единственное изменение в дереве r4 — содержимое `/system_ext/bin/qw1-tablet-boot`. Владелец и группа 0:2000, режим 0755, метка `u:object_r:qw1_tablet_exec:s0`. Профиль подписи установщика, версия клиента в /data и регистрация требуют отдельной проверки на устройстве.

## Как повторить сборку

1. Скачайте вложения выпуска r3, проверьте SHA-256 архива и распакуйте его через zstd. Из смонтированного для чтения образа возьмите `system/lib/libcutils.so`. SHA-256 библиотеки — `78a443372f1151a04fdc9e13621cc7a93bdf57d8667af67efe7ebc3704dd6efe`.
2. В пустом каталоге сохраните два файла из [Tablet Client](https://github.com/xvoids/Tablet_client/tree/8e1ec476e3f0159b7a3be1219374bee860aa1973/android17/native). Сохраните tabletBoot.c под именем launcher.c, tabletProvision.c — под собственным именем. Положите рядом libcutils.so. Сохраните [заголовок AOSP](https://android.googlesource.com/platform/system/core/+/2de25eeaec5500f0bfbc5d1ae320ca8c702e39f6/libcutils/include/cutils/sockets.h) как cutils/sockets.h.
3. На Mac укажите компилятор из Android NDK 30.0.16248370 и выполните команду ниже. Имя исходного файла входит в таблицу символов ELF.

```sh
"$ANDROID_NDK_ROOT/toolchains/llvm/prebuilt/darwin-x86_64/bin/armv7a-linux-androideabi37-clang" \
  -std=c11 -D_GNU_SOURCE -Wall -Wextra -Werror -Os -fpie -pie -I. \
  launcher.c tabletProvision.c -L. -lcutils -o qw1-tablet-boot
```

4. В Linux с поддержкой EROFS используйте erofs-utils 1.5-1, liblz4-1 1.9.4-1, rsync с ACL/xattr и GNU coreutils. Временный каталог должен поддерживать Linux xattr, владельцев, hardlink и иметь не менее 3 ГиБ свободного места. Передайте полный путь к образу r3, собранному ELF и новому выходному файлу.

```sh
sudo tools/repack-mng-stop-r4 r3.img qw1-tablet-boot system-r4.img
```

Сценарий проверяет SHA-256 обоих входов, сохраняет UUID и размер раздела, декодирует EROFS и сравнивает содержимое и метаданные двух смонтированных деревьев. В erofs-utils 1.5 параметр -T задаёт одну дату всем файлам даже совместно с --preserve-mtime. Для воспроизводимости используется SOURCE_DATE_EPOCH от исходного commit, который позже всех временных меток в r3.

## Границы проверки

На TEST установлен r2. Аппаратная проверка r4, остановка работающей трансляции из уведомления и автопоказ TCN-0001 в QW1 остаются открытыми. Для испытания обновления нужны утверждённая подпись APK и штатное восстановление после оставшейся метки прежней загрузки. Установка одного r4 не заменяет клиент выпуска 89, который прекращает захват в Enforcing. [Состояние Tablet Client и установщика](ANDROID17-MNG-INSTALLER-R3.md).

Для обновления после явной команды «Остановить» есть ещё одна проверка. В текущем кандидате установщик при смене версии запускает пробный сеанс до обработки keepStopped. Сохранение запрета следующего автозапуска само по себе не доказывает отсутствия кратковременной передачи при обновлении. На TEST такое обновление не проводилось. Перед серийным выпуском следует проверить отсутствие кадров во время обновления остановленного клиента. [Порядок операций в исходниках](https://github.com/xvoids/Tablet_client/blob/8e1ec476e3f0159b7a3be1219374bee860aa1973/tools/native/tabletSetup.c#L1474).

## Результат двух сборок

Размер system.img — 973078528 байт. SHA-256 обеих независимо упакованных копий — 073698baa9b6268ea853039761a1430563972219ba1901da8971e2bb8a48ac23. Прошли полное декодирование fsck.erofs --extract и сверка rsync -aHAXnic с наносекундной точностью времени. Изменились только размер и содержимое обработчика. Проверены ELF, UID, GID, режим и метка SELinux. В чистом каталоге Mac из опубликованных исходников и библиотеки r3 повторно собран побайтно идентичный ELF. [Скачать архив и манифест SHA-256](https://github.com/xvoids/Android-17/releases/tag/k518-a17-mng-stop-r4-test).

После публикации оба вложения выпуска заново скачаны из GitHub в пустой каталог. Сверены тег и исходный commit, SHA-256 архива и распакованного раздела. Скачанный образ прошёл полный проход fsck.erofs --extract. Проверка не обращалась к планшету или серверу QW1.

## Восстановление остановленного выпуска после перезагрузки

В исходниках следующего установщика для API 37 добавлен путь восстановления существующей регистрации после отказа контроллера. Изменение входит в [Tablet Client PR 152](https://github.com/xvoids/Tablet_client/pull/152) с [commit 7bebcc6](https://github.com/xvoids/Tablet_client/commit/7bebcc6363505221e1bac57a520dfc838d3b0f7f). Опубликованный образ r4 этого изменения установщика ещё не содержит.

Операция из APK проверяет входящий подписанный комплект. При выключенном автопоказе и наличии оставшихся служебных записей установщик также проверяет подпись и хеш уже выбранного выпуска. Он использует общий код штатного восстановления. Код сверяет UUID текущего ядра, тип и владельца метки, блокировку контроллера и состояние двух сокетов. Метка той же загрузки даёт отказ. Метка прошлой загрузки архивируется, а сокеты прежних процессов удаляются только после проверки, что никто их не слушает. Регистрация, выбор текущей и предыдущей версии и журнал setupRuntime.log сохраняются. Повтор после ошибки синхронизации подтверждает запись в обоих каталогах.

Проверка на Mac прошла на двух отдельных загрузках Linux arm64 под QEMU с одним временным ext4. Первый запуск сохранил контрольные записи и подтвердил отказ в восстановлении внутри той же загрузки. Второй получил другой UUID от ядра, восстановил состояние и повторил операцию. Сверены сохранённые записи, байты прежней метки и отсутствие разрешения автозапуска. Для каждого запуска прошли также проверки занятой блокировки, повреждённых записей и сбоев unlink/fsync. На стенде использовалась искусственная регистрация.

Для повторения возьмите указанный commit Tablet Client, Zig, QEMU, squashfs-tools, e2fsprogs и Linux arm64 с поддержкой squashfs, ext4, procfs и virtio-blk. Укажите пустой временный каталог в OUT и путь к ядру в KERNEL. Команды рассчитаны на Bash на Apple Silicon.

```bash
mkdir -p "$OUT/root"/{dev,proc,tmp,mnt} "$OUT/seed"
cc=(zig cc -target aarch64-linux-musl -D_GNU_SOURCE -std=c11 -O2 -ffunction-sections
    -fdata-sections -Isrc -Itools/recovery -static -Wl,--gc-sections)
shared=(tools/recovery/installedRecovery.c src/supervisor.c)
"${cc[@]}" tests/updates/k518Postboot.c "${shared[@]}" -o "$OUT/root/init"
"${cc[@]}" tests/updates/retireInitialCandidate.c "${shared[@]}" \
  -Wl,--wrap=unlinkat,--wrap=fsync -o "$OUT/root/regression"
mksquashfs "$OUT/root" "$OUT/probe.squash" -all-root -no-xattrs -noappend -comp gzip
printf 'fixture-v1\n' > "$OUT/seed/k518-recovery-test"
dd if=/dev/zero of="$OUT/fixture.img" bs=1m count=16
mke2fs -q -t ext4 -F -d "$OUT/seed" "$OUT/fixture.img"
for boot in 1 2; do
  qemu-system-aarch64 -nodefaults -machine virt,accel=hvf -cpu host -smp 1 -m 256M \
    -nographic -serial stdio -monitor none -no-reboot -kernel "$KERNEL" \
    -drive "file=$OUT/probe.squash,format=raw,if=virtio,readonly=on" \
    -drive "file=$OUT/fixture.img,format=raw,if=virtio" \
    -append 'console=ttyAMA0 root=/dev/vda rootfstype=squashfs ro init=/init panic=1 quiet' \
    > "$OUT/boot-$boot.log" 2>&1 || exit 1
  grep -F 'PASS saved selection, registration and stopped state' "$OUT/boot-$boot.log" || exit 1
done
```

Отдельно проверены все четыре вложения [официального выпуска 89](https://github.com/xvoids/Tablet_client/releases/tag/tabletSetup89-api37-test) по SHA256SUMS. Из проверенного ELF извлечены встроенные bundle, открытый ключ и DEX-верификатор. Штатный Java-верификатор на Mac вернул ожидаемый хеш манифеста. Изменение одного байта пакета дало код 78 без выдачи хеша. С этими вложениями полностью скомпонован tabletSetup для ARMv7 API 37 и API 25 с NDK 30.0.16248370. Добавленный путь менеджера компилируется только для API 37.

Для аппаратной приёмки остаются согласование совместимой подписи APK, установка на подготовленный TEST и проверка его настоящего эфира. При переходе на совершенно новый выпуск установщик пока запускает пробный сеанс для проверки кодировщика и связи до применения keepStopped. Приведённый тест подтверждает сохранение остановки самой процедурой восстановления. Он не подтверждает отсутствие кадров при пробном сеансе нового выпуска.
