# Постоянный диагностический журнал K518

В образах Android17_MNG сборщик `mng_boot_trace` и маркеры загрузки остаются в прошивке после успешного старта. Сбор начинается в `post-fs-data` и продолжается при работе Android. Событие `sys.boot_completed=1` записывает маркер завершения. При следующей загрузке сбор возобновляется с историей в том же файле.

Хранилище `/data/misc/logd/mng-boot.db` содержит последние **10 000 строк** отобранного вывода logcat в сумме по всем загрузкам. После заполнения каждая новая строка вытесняет ровно одну самую старую. Порядок задаётся столбцом `seq`, в том числе при переводе часов. Идентификатор загрузки хранится в `boot`. Буферы, уровни и теги заданы в [init-сценарии](../aosp/device/tcn/k518/bootlog/mng-k518-boot-trace.rc). Строки стека учитываются по отдельности. Разделители буферов logcat пропускаются. Сборщик сохраняет строки транзакциями. При внезапном выключении доступна последняя завершённая транзакция. До запуска сборщика и монтирования записываемого `/data` отдельные ранние сообщения могут быть утрачены.

## Прочитать журнал через ADB

Укажите серийный номер нужного устройства из `adb devices -l`. Следующие команды рассчитаны на авторизованный сервисный ADB и штатный доступ `su 0` на K518. Для текущего состояния после установки образа ожидаются `running` и `1`.

```bash
SERIAL='USB_SERIAL'   # подставить серийный номер из adb devices -l
adb -s "$SERIAL" shell 'getprop init.svc.mng_boot_trace; getprop sys.boot_completed'
db=/data/misc/logd/mng-boot.db
umask 077
adb -s "$SERIAL" exec-out "su 0 sqlite3 -readonly -cmd '.timeout 5000' $db 'SELECT line FROM lines ORDER BY seq;'" > k518-boot.txt
adb -s "$SERIAL" shell "su 0 sqlite3 -readonly -cmd '.timeout 5000' $db 'SELECT count(*), min(seq), max(seq) FROM lines;'"
```

Команда экспорта читает согласованный снимок и сохраняет строки на компьютере от старых к новым. Чтобы получить последние 100 строк, выполните:

```bash
adb -s "$SERIAL" shell "su 0 sqlite3 -readonly -cmd '.timeout 5000' $db 'SELECT line FROM (SELECT seq,line FROM lines ORDER BY seq DESC LIMIT 100) ORDER BY seq;'"
```

Для разбора перезагрузок выведите диапазоны `seq` отдельно для каждого `boot`. Учитываются только строки, попавшие в последние 10 000. Проверяйте размер, содержимое и время отдельных маркеров. Пустой файл не подтверждает завершение стадии.

```bash
adb -s "$SERIAL" shell "su 0 sqlite3 -readonly -cmd '.timeout 5000' $db 'SELECT boot,min(seq),max(seq),count(*) FROM lines GROUP BY boot ORDER BY min(seq);'"
adb -s "$SERIAL" shell 'su 0 ls -lt /data/misc/logd/mng-stage-*'
```

## После возврата рабочего system

Если восстановили только `system` и сохранили `/data`, экспортируйте журнал теми же командами. Рабочий образ TEST содержит `/system/bin/sqlite3`. Образ без сборщика может вернуть пустое значение свойства `init.svc.mng_boot_trace`.

Если SQLite в режиме чтения сообщает, что после аппаратного выключения требуется восстановление транзакции, сначала убедитесь, что после отката сборщик остановлен или отсутствует. Скопируйте базу и существующий файл `-journal` в отдельную приватную папку, затем откройте **локальные копии** вместе. Этот путь предназначен только для неподвижной базы.

```bash
umask 077
dest=$(mktemp -d)
adb -s "$SERIAL" exec-out "su 0 cat $db" > "$dest/mng-boot.db" &&
if adb -s "$SERIAL" shell "su 0 test -f $db-journal"; then
    adb -s "$SERIAL" exec-out "su 0 cat $db-journal" > "$dest/mng-boot.db-journal"
fi
sqlite3 "$dest/mng-boot.db" 'PRAGMA integrity_check;'
sqlite3 -readonly "$dest/mng-boot.db" 'SELECT line FROM lines ORDER BY seq;' > "$dest/k518-boot.txt"
```

Журналы с рабочего устройства могут содержать данные приложений. Храните экспорт в сервисном контуре. В Git публикуйте команды и результаты проверок без содержимого журнала.

## Включить в сборку и проверить

1. Используйте `sqlite3.h` из выбранной ревизии AOSP (`external/sqlite/dist/sqlite-default`) и `system/lib/libsqlite.so` совместимой 32-битной сборки K518. На Mac выполните `ANDROID_NDK_ROOT=/path/to/ndk tools/build-k518-bootlog HEADER_DIR LIB_DIR OUTPUT`. В данном прогоне использован NDK 30.0.16248370. Заголовки и библиотека нужны только при сборке, на планшете используется системная SQLite.
2. Перед упаковкой EROFS под Linux выполните `tools/install-k518-bootlog STAGING_ROOT OUTPUT`. Корень должен содержать `system/bin/logcat` и `system/bin/sqlite3`. Сборщик получает метку `logcat_exec`. Штатный переход init запускает его в домене `logpersist`, с UID `logd` и группой `log` для чтения системных буферов. Проверьте собранный init-сценарий с `host_init_verifier`, права и метки в упакованном образе и `fsck.erofs`.
3. На Mac выполните `python3 aosp/device/tcn/k518/bootlog/tests/check.py`. Тест подаёт синтетические записи, проходит границы 9 999, 10 000, 10 001 и более двух оборотов, повторный запуск и новую загрузку. Отдельно проверяет чтение во время работы и целостность после завершения процесса сигналом.
4. На согласованном TEST при SELinux Enforcing подтвердите `sys.boot_completed=1` и `init.svc.mng_boot_trace=running`. Снимите `max(seq)`, отправьте диагностическую метку через `adb -s "$SERIAL" shell log -p w -t MngBootlogCheck after-boot`, затем подтвердите её появление в экспорте и рост `max(seq)`. Проверьте продолжение записи после следующей перезагрузки и наличие строк обеих загрузок. Если загрузка остановилась, извлеките журнал после разрешённого возврата рабочего `system`.
