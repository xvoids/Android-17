# Android17_MNG r6 для TCN K518-C-V1.7

Образ создан из [r5](https://github.com/xvoids/Android-17/releases/tag/k518-a17-mng-trial-r5-test). В системном установщике и APK 17.19 находится один подписанный поток Tablet Client 90. Нативный комплект проверен по открытому якорю выпуска 89. APK проверен Android Build Tools, его сертификат совпал с сертификатом 17.18 из проверенного комплекта TEST. Профиль шлюза содержит SHA-256 этого сертификата и прежний идентификатор продукта tablet-client. Профили остальных программ и правила доступа сохранены.

**Поставка:** [APK-установщик, tabletSetup и контрольные суммы](https://github.com/xvoids/Tablet_client/releases/tag/tabletSetup90-api37-test). Исходный commit e0e9d70dc5dda93f301f0e7197978069b8ee6e4d принят в Tablet_client_API37. Нативные компоненты собраны на Mac в режиме Release для armeabi-v7a с графическим путём API 37. Подписанный код адаптера совпадает с выпуском 89. Контейнер подписания изолирован от сети. Применён штатный BundlePackager, затем BundleStream проверил выпуск. При подготовке r6 ключи и данные регистрации в образ не добавлялись.

## Воспроизведение

Скачать образ r5, сжатый r6 и файл SHA256SUMS из [выпуска r6](https://github.com/xvoids/Android-17/releases/tag/k518-a17-mng-r6-test). Поместить рядом APK и tabletSetup из выпуска 90, предварительно сверив их с SHA256SUMS клиента. На Linux с Android Build Tools, EROFS 1.5, rsync и xxd выполнить из каталога загрузки:

```bash
set -euo pipefail
zstd -d system-mng-k518-trial-r5.img.zst -o r5.img
cp tabletSetup qw1-tablet-setup
digest=$(apksigner verify --print-certs TabletClient-Android17-Installer.apk |
  awk -F': ' '/certificate SHA-256 digest/{print $2}')
[[ $digest =~ ^[0-9a-f]{64}$ ]]
printf '%s' "$digest" | xxd -r -p > io.qw1.tablet.client.installer
printf 'tablet-client' >> io.qw1.tablet.client.installer
sudo /path/to/tools/repack-mng-r6 . system-mng-k518-r6.img
sha256sum -c SHA256SUMS
```

Сценарий сверяет SHA-256 трёх входов, проверяет EROFS полным чтением и сравнивает содержимое и метаданные с r5. Разрешены изменения двух файлов: системного установщика и профиля вызывающего пакета. Для аппаратной приёмки нужны загрузка в Enforcing, успешное обновление через APK поверх 17.18, сохранение регистрации, поступление свежих кадров в QW1 после перезагрузки и остановка через уведомление.

Размер раздела 973078528 байт, SHA-256 `79d70bcf3601161462f4d7ec10870a63ccade21e414e81bfb75701da15965494`. Полное чтение EROFS прошло. Сравнение с r5 подтвердило изменения только двух указанных файлов.

## Проверка опубликованной поставки

С GitHub повторно скачаны шесть файлов выпуска Tablet Client 90 и два файла r6. Контрольные суммы совпали. Из скачанных APK и tabletSetup сформированы входы для повторной упаковки. Скачанный образ прошёл полное чтение EROFS. Повторно собранный раздел совпал с ним побайтно. Эти проверки выполнены на Mac в отдельной Linux VM; проверка эфира требует установки на TEST.

## Испытание на TEST

В Loader считан исходный раздел system целиком: он побайтно совпал с резервным r2. Записан только system r6. Полное независимое чтение после записи совпало с r6. Android загрузился в SELinux Enforcing, netd и android17_mng_control запущены. APK 17.19 установился поверх 17.18 с сохранением данных пакета.

В интерфейсе получен ответ «Установщик прошивки недоступен». Init зарегистрировал отказ при создании qw1_tablet_setup. В RC в качестве контекста самого сокета указан тип файла его пути. В журнале AVC виден отказ init на create для qw1_tablet_setup_socket. В plat_file_contexts r6 отсутствует отдельная запись для /dev/socket/qw1_tablet_setup. Выпуск нативной службы 90 через APK на r6 активировать не удалось. Появление живого изображения в QW1 не подтверждено.
