# K518 Android17_MNG r10

На TEST с r9 и SELinux Enforcing подтвердили, что после сбоя выпуска 89 остался supervisor.active. Управляющий сокет отсутствовал. Служебная остановка и перезагрузка позволили штатному APK 17.19 подготовить подписанный выпуск 90. Регистрация TCN-0001 сохранилась. Пробное включение завершилось кодом 78. Выпуск 89 остался выбранным, 90 остался кандидатом.

В журнале попытки есть запрет поиска input_service доменом qw1_tablet. Для API 37 это обращение к службе input в tabletInput.cpp. При отказе android_input_open возвращает false, а worker_main переводит обработчик ввода в карантин. Этот отказ подтверждён для управления. Связь со всеми симптомами запуска пока не установлена.

В r10 добавлено только разрешение find. Проверка с политикой vendor TEST подтвердила разрешение find и запрет add. Для упаковки запустить под Linux от root: bash tools/repack-mng-r10 INPUT_DIRECTORY OUTPUT_IMAGE. Рядом с INPUT_DIRECTORY должен находиться r9/system-mng-k518-r9.img. Упаковщик проверяет SHA-256 исходника, целостность EROFS и сравнивает содержимое и атрибуты двух смонтированных деревьев.

Образ r10: 973078528 байт, SHA-256 add7f0a423cfdb0ceb69aed99d5d6df2c11e8f546c2dc860c0e940ba906d1663. Проверка fsck.erofs прошла. Изменились только plat_sepolicy.cil и plat_sepolicy_and_mapping.sha256. Проверка на TEST ожидается.

## Проверка на TEST

В Loader исходный system совпал с резервной копией r9. Первая запись остановилась на временном файле Mac. В том же сеансе записан только system (LBA 737280, 1900544 сектора). Полное обратное чтение в файл на NVMe совпало побайтно с r10. Android загрузился, SELinux Enforcing, netd и android17_mng_control работают. Установщик показывает TCN-0001 и https://qw1.io.

До открытия APK в QW1 отображалось «Ожидание изображения», управление недоступно. После штатного включения журнал TabletSetup показал phase=resume registered installation exit=78. Сохранились candidate.bin, prepare.bin, supervisor.active и boot-enable.pending; supervisor.control и boot-enabled.bin отсутствовали. status_ready=1, служба qw1_tablet остановлена. Проверка stoppedCandidate требует отсутствия supervisor.active. Для продолжения требуется восстановление прерванной пробной установки. Нажатия и свайпы в QW1 не подтверждены.
