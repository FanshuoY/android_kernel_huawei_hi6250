#!/usr/bin/env bash
# ==============================================================================
# Fastboot Kernel Flasher for HiSilicon Kirin 659 (Hi6250)
# Phenix SukiSU Nova
# ==============================================================================
set -euo pipefail

RED='\033[0;31m'; GREEN='\033[0;32m'; BLUE='\033[0;34m'; YELLOW='\033[1;33m'; NC='\033[0m'
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

echo -e "${BLUE}====================================================${NC}"
echo -e "${BLUE} HiSilicon Kirin 659 SukiSU Fastboot Flasher        ${NC}"
echo -e "${BLUE}====================================================${NC}"

if ! command -v fastboot >/dev/null 2>&1; then
    echo -e "${RED}[!] Error: 'fastboot' not found in PATH.${NC}"
    echo "    Install Android platform-tools or add them to PATH."
    exit 1
fi

echo -e "${YELLOW}[*] Scanning for Fastboot device...${NC}"
DEVICE=$(fastboot devices | awk '{print $1}' | head -n 1)
if [ -z "$DEVICE" ]; then
    echo -e "${RED}[!] No fastboot device detected.${NC}"
    echo "    1. Power off phone completely."
    echo "    2. Hold Volume Down and plug the USB cable into the PC."
    echo "    3. Wait for FASTBOOT & RESCUE MODE."
    exit 1
fi
echo -e "${GREEN}[+] Detected device: ${DEVICE}${NC}"

# Prefer enforcing. Pass an explicit image path as the first argument to override.
TARGET_IMG="${1:-}"
if [ -z "$TARGET_IMG" ]; then
    for pattern in \
        "Phenix_SukiSU-enforcing-*.img" \
        "../../out_images/Phenix_SukiSU-enforcing-*.img" \
        "Phenix_SukiSU-permissive-*.img" \
        "../../out_images/Phenix_SukiSU-permissive-*.img"; do
        for f in $pattern; do
            if [ -f "$f" ]; then TARGET_IMG="$f"; break 2; fi
        done
    done
fi

if [ -z "$TARGET_IMG" ] || [ ! -f "$TARGET_IMG" ]; then
    echo -e "${RED}[!] No Phenix_SukiSU image found.${NC}"
    echo "    Put the image beside this script, or pass its path:"
    echo "    ./flash.sh /path/to/Phenix_SukiSU-enforcing-*.img"
    exit 1
fi

echo -e "${BLUE}[*] Target image:${NC} $TARGET_IMG"
echo -e "${YELLOW}[!] Target partition:${NC} kernel (never boot on Kirin 659)"
read -rp "Proceed with flashing? (y/N): " CONFIRM
if [[ ! "$CONFIRM" =~ ^[Yy]$ ]]; then
    echo "Flashing aborted."
    exit 0
fi

echo -e "${YELLOW}[*] Flashing kernel partition...${NC}"
fastboot flash kernel "$TARGET_IMG"

echo -e "${GREEN}[+] Kernel flashed successfully.${NC}"
read -rp "Reboot device now? (Y/n): " REBOOT_CONFIRM
if [[ ! "$REBOOT_CONFIRM" =~ ^[Nn]$ ]]; then
    echo -e "${BLUE}[*] Rebooting into system...${NC}"
    fastboot reboot
fi
echo -e "${GREEN}[+] Done.${NC}"
