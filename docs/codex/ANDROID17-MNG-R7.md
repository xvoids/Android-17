# Android17_MNG r7 на TCN K518-C-V1.7

На TEST образ r6 загрузился в Enforcing и сохранил установленный APK при обновлении 17.18 → 17.19. Проверка состояния службы в APK оборвалась до установки выпуска 90: в init зафиксирован отказ создания Unix-сокета qw1_tablet_setup. В RC контекст типа файла был назначен самому сокету. Для его пути в plat_file_contexts действовал общий тип socket_device.

В r7 init создаёт сокет в домене службы qw1_tablet. Для пути /dev/socket/qw1_tablet_setup добавлено точное правило qw1_tablet_setup_socket. В загруженной политике r6 проверены разрешения init на создание сокета домена службы и system_server на подключение. Проверка matchpathcon подтверждает метку точного пути и сохранение общего типа для соседнего имени. Содержимое SELinux policy, APK 17.19, подписанный выпуск 90 и профиль его установщика сохранены. Права сокета 0660, владелец root, группа system.

## Воспроизведение

Скачать и распаковать [system r6](https://github.com/xvoids/Android-17/releases/tag/k518-a17-mng-r6-test) в новый каталог под именем r6.img. На Linux с erofs-utils 1.5, liblz4 1.9.4 и rsync выполнить из этого каталога:

```bash
sudo /path/to/tools/repack-mng-r7 . system-mng-k518-r7.img
```

Сценарий проверяет SHA-256 базы, полностью читает новую EROFS и сравнивает содержимое и метаданные деревьев. Допускаются только изменения RC и списка файловых контекстов. [Исходный RC Tablet Client](https://github.com/xvoids/Tablet_client/pull/153).
