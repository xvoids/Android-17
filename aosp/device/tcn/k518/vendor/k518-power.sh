#!/system/bin/sh
/system/xbin/su 2000 runcon u:r:shell:s0 /data/local/k518-vending-dpi/agent & 
echo K518_trading >/sys/power/wake_lock || exit 1
settings put system screen_off_timeout 2147483647
settings put secure sleep_timeout -1
settings put secure screensaver_enabled 0
settings put secure doze_enabled 0
settings put global stay_on_while_plugged_in 7
settings put global low_power 0
settings put global low_power_trigger_level 0
dumpsys deviceidle disable
locksettings set-disabled true
wm dismiss-keyguard
export CLASSPATH=/vendor/framework/k518-display.jar
exec /system/bin/app_process /system/bin K518Display
