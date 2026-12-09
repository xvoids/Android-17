#!/system/bin/sh
# Keep the K518 board watchdog alive with the pulse used by the factory service.
count=0
while true; do
    if ! echo 0x0 > /proc/driver/hardwareDog; then
        /system/bin/log -p e -t K518Watchdog "Could not signal board watchdog"
        exit 1
    fi
    count=$((count + 1))
    if [ "$count" -eq 1 ] || [ $((count % 6)) -eq 0 ]; then
        /system/bin/log -t K518Watchdog "pulse=$count"
    fi
    /system/bin/sleep 10
done
