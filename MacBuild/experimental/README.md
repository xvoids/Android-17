# Незавершённый нативный порт

darwin-session.patch сохраняет разницу для 52 файлов из рабочего дерева пробной сборки Darwin. В baselines.json в каждой строке указаны путь от корня AOSP, исходный commit проекта, SHA-256 исходных и изменённых байтов. Для восстановления эксперимента на чистом дереве сначала сверьте исходные хеши, затем примените патч от корня AOSP и скопируйте HOST_arm64.mk в build/make/core/clang/. Сверьте конечные хеши. Часть изменений уже входит в отдельные патчи MacBuild. Выберите один способ их применения.

Для базовой методики используйте ../README.MD. Сводный патч содержит в том числе экспериментальные изменения вариантов тестовых модулей. Полный нативный прогон образов с этим патчем ещё предстоит проверить.

pack/ext4tar.c и pack/overlay-tar.py — исходники экспериментального переноса метаданных ext4 через PAX и внесения системных изменений при упаковке на Mac. Для принятого образа используйте путь восстановления из релиза. Проверка и упаковка исходного кандидата Linux описаны в [корневом README](../../README.md#образы-system-и-vendor1-из-исходников).

В graph/input-paths.txt.gz сохранён список относительных путей из эксперимента по сокращению дерева. graph/projects.tsv сопоставляет проекты, число ссылок и исходные ревизии. graph/sdk-inputs.txt перечисляет входы SDK, graph/reference-storage.txt — распределение объёма по категориям эталонной сборки. Это наблюдения для выбора состава следующего чистого прогона. Полнота списка для Darwin и пиковый объём всей сборки пока не подтверждены. graph/memchr-results.json хранит отдельные измерения Rust, приведённые в проектном контексте.

Текущий эталон Linux устанавливает из `system/` два отдельных фрагмента VINTF для K518, `compatibility_matrix.k518-legacy.xml` и `manifest/k518-vndk29.xml`. Старый эксперимент `overlay-tar.py` редактирует общие XML и ещё не воспроизводит эту раскладку. Для итоговой сверки нативной упаковки нужны те же фрагменты, их пути и метаданные, а также `checkvintf` с конфигурацией ядра TEST.

На macOS ARM64 проверена утилита `ext4tar` с библиотеками AOSP e2fsprogs
`3eb17241db7cd4408cc1bce9d25b602465ace8ff` и Homebrew libarchive. Для
e2fsprogs использовалась отдельная папка вывода, SDK macOS 15.4 и
`configure --disable-nls --disable-uuidd --disable-fuse2fs --disable-defrag`,
затем `make libs`. При линковке `ext4tar.c` использованы `libext2fs.a`,
`libcom_err.a` и `-larchive`.

AOSP erofs-utils `abbde14092ad3abd8908b864fa9b04685820577b` собран
нативно через `autoreconf -fi`, `configure` и `make` с Homebrew LZ4.
При упаковке на Mac обязательно укажите `-b4096`. На этой машине
`mkfs.erofs` без флага выбирает 16 КиБ. Проверенная цепочка для
тестовой файловой системы:

```bash
ext4tar fixture.ext4 > fixture.pax
mkfs.erofs --tar=f -b4096 -zlz4hc,9 -T 1796072400 fixture.erofs fixture.pax
fsck.erofs --extract=fixture-output fixture.erofs
dump.erofs -s fixture.erofs
dump.erofs --path=/system/etc/probe fixture.erofs
```

Проверены блок 4096 байт, данные, режим 0640, владелец, жёсткая и
символическая ссылки. Тестовая метка `security.selinux` сохранилась в PAX,
а в EROFS найдено её значение и подтверждено наличие xattr у тестового
inode. Этим прогоном проверены инструменты упаковки. Содержимое
`system.img` и соответствие VINTF проверяются после сборки целевого дерева.

Упаковка vendor на Mac выполняется через `MacBuild/pack-vendor RAW_VENDOR_IMG
vendor1-prefix.img`. Добавьте в `PATH` каталоги с `e2fsck` и `dumpe2fs`.
Из описанной сборки e2fsprogs их можно получить целями `make -C e2fsck e2fsck`
и `make -C misc dumpe2fs`. На тестовой ext4 проверены побайтовое совпадение
исходного префикса, нулевое дополнение до 234 881 024 байт и `e2fsck -fn`
после дополнения. Проверены отказы для ext2, слишком большого файла
и совпадающих входа и выхода.

Текущий нативный путь упаковки system использует `pack/overlay-tar.c`.
Соберите его нативным Clang с заголовками и библиотекой libarchive из
Homebrew. Добавьте `ext4tar`, `overlay-tar`, `mkfs.erofs` и `fsck.erofs`
в `PATH`. Для упаковки полного комплекта K518 используйте штатный
`MacBuild/pack-test-kit`, который передаёт `debugfs` и выбранный `mng-commit`
в `pack-system`. Прямой вызов имеет вид:

```bash
MacBuild/pack-system AOSP_SYSTEM_IMG RADIO_DIR system.img DEBUGFS MNG_COMMIT
```

На 11 декабря 2026 года упаковщик принимает только MNG r18 commit
`c16db4e2af34b27afdffe38fe3bea816c13ba2d2`. Он проверяет исходный SHA
собранного `plat_sepolicy.cil`, применяет закреплённую текстовую CIL-правку
и добавляет единственный необходимый `/data/tabletSetup\.lock` file context.
Любая другая ревизия или неожиданный исходный хеш останавливает упаковку.
Оригинальный `qw1_tablet.te` не найден в опубликованной истории: это
воспроизводимая трансформация CIL, а не восстановление исходного TE.

Потоковый PAX-путь сохраняет метки SELinux, разворачивает CAPEX, устанавливает
отдельные файлы VINTF K518 и прошивку Wi-Fi, проверяет EROFS и дополняет
образ до 973 078 528 байт. На полном комплекте MNG r18 проверка содержимого
прошла, а `checkvintf` вернул `COMPATIBLE`; осталась известная заметка об
отсутствии kernel FCM version в manifest и kernel release. Полный журнал,
SHA образов и границы проверки находятся в
[`mng-r18-macos-package-2026-12-11.md`](../verification/mng-r18-macos-package-2026-12-11.md).
