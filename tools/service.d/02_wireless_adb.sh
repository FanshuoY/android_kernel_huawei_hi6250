#!/system/bin/sh
# ==============================================================================
# Persistent Wireless ADB & Permanent File Transfer (MTP) on Boot
# Target Path: /data/adb/service.d/02_wireless_adb.sh
# Created by Antigravity & Q.S@RDOR
# ==============================================================================
(
while [ "$(getprop sys.boot_completed)" != "1" ]; do
    sleep 1
done
sleep 2
setprop persist.sys.usb.config mtp,adb
setprop sys.usb.config mtp,adb
svc usb setScreenUnlockedFunctions mtp >/dev/null 2>&1
svc usb setFunctions mtp >/dev/null 2>&1
setprop service.adb.root 1
setprop service.adb.tcp.port 5555
stop adbd
start adbd
) &
