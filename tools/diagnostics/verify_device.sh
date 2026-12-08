#!/usr/bin/env bash
# ==============================================================================
# HiSilicon Kirin 659 (Hi6250) Live Hardware & Kernel Verification Harness
# Created by Antigravity & Q.S@RDOR
# ==============================================================================
set -euo pipefail
export MSYS_NO_PATHCONV=1

if ! command -v adb >/dev/null 2>&1; then
    echo "[-] ERROR: adb not found in PATH" >&2
    exit 1
fi

SERIAL=$(adb devices | awk 'NR>1 && $2=="device" {print $1; exit}')
if [ -z "${SERIAL}" ]; then
    echo "[-] ERROR: No ADB device connected" >&2
    exit 1
fi

echo "[*] Target Device: ${SERIAL}"
BOOT_DONE=$(adb shell getprop sys.boot_completed | tr -d '\r')
UNAME_OUT=$(adb shell uname -a | tr -d '\r')
GOV_L=$(adb shell cat /sys/devices/system/cpu/cpufreq/policy0/scaling_governor | tr -d '\r')
GOV_B=$(adb shell cat /sys/devices/system/cpu/cpufreq/policy4/scaling_governor | tr -d '\r')
FREQ_L=$(adb shell cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_cur_freq | tr -d '\r')
FREQ_B=$(adb shell cat /sys/devices/system/cpu/cpu4/cpufreq/scaling_cur_freq | tr -d '\r')
QDISC=$(adb shell sysctl -n net.core.default_qdisc | tr -d '\r')
TCP_CC=$(adb shell sysctl -n net.ipv4.tcp_congestion_control | tr -d '\r')
ZRAM_ALG=$(adb shell cat /sys/block/zram0/comp_algorithm | tr -d '\r')
CAP=$(adb shell cat /sys/class/power_supply/Battery/capacity | tr -d '\r')
CUR=$(adb shell cat /sys/class/power_supply/Battery/current_now | tr -d '\r')

echo "[*] Boot Completed : ${BOOT_DONE}"
echo "[*] Kernel         : ${UNAME_OUT}"
echo "[*] Governors      : LITTLE=${GOV_L} (${FREQ_L} kHz) | BIG=${GOV_B} (${FREQ_B} kHz)"
echo "[*] Network        : qdisc=${QDISC} | tcp=${TCP_CC}"
echo "[*] ZRAM Algos     : ${ZRAM_ALG}"
echo "[*] Battery        : ${CAP}% (${CUR} mA)"

ROOT_UID=$(adb shell "su -c 'id -u'" | tr -d '\r')
echo "[*] KernelSU Root  : uid=${ROOT_UID}"

DMESG_NOISE=$(adb shell "su -c dmesg" | grep -cE "bfm_process_upp|wifi (wakeup|sleep) cmd send|hw_kstate|hwlog_wq" || true)
echo "[*] dmesg Noise    : ${DMESG_NOISE} matches (expected 0)"

if [ "${BOOT_DONE}" != "1" ] || [ "${GOV_L}" != "interactive" ] || [ "${TCP_CC}" != "bbr" ] || [ "${QDISC}" != "fq" ] || [ "${ROOT_UID}" != "0" ]; then
    echo "[-] VERIFICATION FAILED" >&2
    exit 1
fi

if [ "${DMESG_NOISE}" != "0" ]; then
    echo "[!] WARNING: Legacy telemetry or Wi-Fi printk noise detected in dmesg" >&2
    exit 1
fi

echo "[+] ALL HARDWARE & KERNEL CHECKS PASSED"
