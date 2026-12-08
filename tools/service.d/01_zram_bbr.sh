#!/system/bin/sh
# ==============================================================================
# HiSilicon Kirin 659 (Hi6250) Boot Optimization Service Script
# Target Path: /data/adb/service.d/01_zram_bbr.sh
# Created by Antigravity & Q.S@RDOR
# ==============================================================================

# 1. Initialize 2GB LZ4 ZRAM Swap (eliminates Android 11+ LMK thrashing)
if [ -e /sys/block/zram0 ] && ! grep -q '/dev/block/zram0' /proc/swaps 2>/dev/null; then
    echo lz4 > /sys/block/zram0/comp_algorithm 2>/dev/null || true
    echo 2147483648 > /sys/block/zram0/disksize
    mkswap /dev/block/zram0 >/dev/null 2>&1
    swapon /dev/block/zram0
fi

# 2. Enforce Fair Queue (fq) pacing + Google BBR TCP Congestion Control
sysctl -w net.core.default_qdisc=fq >/dev/null 2>&1
sysctl -w net.ipv4.tcp_congestion_control=bbr >/dev/null 2>&1

# 3. Enforce interactive CPU governor on LITTLE & BIG clusters
# (Prevents Kirin 659 Linux 4.9 schedutil RT DL max-frequency idle drain)
for policy in /sys/devices/system/cpu/cpu0/cpufreq /sys/devices/system/cpu/cpu4/cpufreq; do
    if [ -e "${policy}/scaling_governor" ]; then
        echo interactive > "${policy}/scaling_governor"
    fi
done
