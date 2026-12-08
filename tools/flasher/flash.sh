#!/usr/bin/env bash
# ==============================================================================
# Fastboot Kernel Flasher for HiSilicon Kirin 659 (Hi6250)
# Created by Antigravity & Q.S@RDOR
# ==============================================================================
set -euo pipefail

RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m'

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

echo -e "${BLUE}====================================================${NC}"
echo -e "${BLUE} HiSilicon Kirin 659 Fastboot Kernel Flasher        ${NC}"
echo -e "${BLUE}====================================================${NC}"

# 1. Verify fastboot binary
if ! command -v fastboot >/dev/null 2>&1; then
    echo -e "${RED}[!] Error: 'fastboot' command not found in PATH.${NC}"
    echo "    Please install Android platform-tools or add them to your environment."
    exit 1
fi

# 2. Check connected device
echo -e "${YELLOW}[*] Scanning for device in Fastboot Mode...${NC}"
DEVICE=$(fastboot devices | awk '{print $1}' | head -n 1)

if [ -z "$DEVICE" ]; then
    echo -e "${RED}[!] No fastboot device detected.${NC}"
    echo "    1. Power off phone completely."
    echo "    2. Hold Volume Down and plug USB cable into PC."
    echo "    3. Wait for white FASTBOOT & RESCUE MODE screen."
    exit 1
fi

echo -e "${GREEN}[+] Detected Device Serial: ${DEVICE}${NC}"

# 3. Locate target image
TARGET_IMG=$(ls -1 Phenix_KSU-permissive-*.img 2>/dev/null | head -n 1 || true)
if [ -z "$TARGET_IMG" ]; then
    TARGET_IMG=$(ls -1 ../../out_images/Phenix_KSU-permissive-*.img 2>/dev/null | head -n 1 || true)
fi

if [ -z "$TARGET_IMG" ] || [ ! -f "$TARGET_IMG" ]; then
    echo -e "${RED}[!] Error: No Phenix_KSU-permissive-*.img found to flash.${NC}"
    exit 1
fi

echo -e "${BLUE}[*] Target Image:${NC} $TARGET_IMG"
echo -e "${YELLOW}[!] Target Partition:${NC} kernel (NEVER boot on Kirin 659)"

read -rp "Proceed with flashing? (y/N): " CONFIRM
if [[ ! "$CONFIRM" =~ ^[Yy]$ ]]; then
    echo "Flashing aborted."
    exit 0
fi

echo -e "${YELLOW}[*] Flashing kernel partition...${NC}"
fastboot flash kernel "$TARGET_IMG"

echo -e "${GREEN}[+] Kernel flashed successfully!${NC}"
read -rp "Reboot device now? (Y/n): " REBOOT_CONFIRM
if [[ ! "$REBOOT_CONFIRM" =~ ^[Nn]$ ]]; then
    echo -e "${BLUE}[*] Rebooting into system...${NC}"
    fastboot reboot
fi

echo -e "${GREEN}[+] Done!${NC}"
