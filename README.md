# android_kernel_huawei_hi6250

Production-grade Linux 4.9.337 kernel with in-tree KernelSU-Next for Huawei Kirin 659 platforms.

[![Build](https://github.com/qsardor/android_kernel_huawei_hi6250/actions/workflows/main.yml/badge.svg)](https://github.com/qsardor/android_kernel_huawei_hi6250/actions)
[![KernelSU-Next](https://img.shields.io/badge/KernelSU--Next-v3.4.2%20(33355)-blue.svg)](https://github.com/KernelSU-Next/KernelSU-Next)
[![UAPI](https://img.shields.io/badge/UAPI-v5-brightgreen.svg)]()
[![SusFS](https://img.shields.io/badge/SusFS-v1.5.5-purple.svg)]()
[![AnyKernel3](https://img.shields.io/badge/Recovery-AnyKernel3-red.svg)]()
[![Metamodule](https://img.shields.io/badge/Metamodule-Hybrid%20Mount-orange.svg)]()
[![Post-Mortem](https://img.shields.io/badge/Documentation-Post--Mortem%20%26%20Traps-success.svg)](POSTMORTEM.md)
[![Survival Guide](https://img.shields.io/badge/Architecture-Survival%20Guide-blueviolet.svg)](docs/KIRIN659_SURVIVAL_GUIDE.md)
[![License](https://img.shields.io/badge/License-GPL%20v2-green.svg)](LICENSE)

<p align="center">
  <img src="./docs/ksu_working.png" width="340" alt="KernelSU-Next v3.4.2 Working on Huawei P20 Lite" />
</p>

---

## 🎯 The "Why"

Standard upstream KernelSU dropped support for legacy non-GKI Linux 4.9 kernels, while generic KernelSU-Next v3.4.0+ GKI kprobes break Huawei Kirin SELinux memory architecture (`pmalloc`). 

This project provides a fully patched, battery-optimized Linux 4.9.337 kernel with in-tree **KernelSU-Next v3.4.2 (33355)** featuring:
* **UAPI Version 5 & Version Tag ioctls (98 & 99):** Eliminates the legacy "Kernel update required" card in the official KernelSU-Next Manager.
* **Ultra-Legacy LSM Manual Hooking:** Intercepts `ops->bprm_set_creds` and `ops->file_permission` directly in the LSM table without kprobe instability.
* **Full Metamodule & Zygisk Support:** Out-of-the-box compatibility with **Hybrid Mount** (OverlayFS 6.2.3 backport) and **BreZygisk**.
* **Native SusFS 1.5.5 Stealth:** Full kernel-level hiding for KernelSU mounts, suspicious paths, open-redirects, and kstat spoofing to bypass Play Integrity (MEETS_DEVICE_INTEGRITY / STRONG) and banking apps.
* **Dual Flashing Architecture:** Supports both raw Fastboot partition flashing (`fastboot flash kernel`) and on-device **AnyKernel3** recovery zip installation (TWRP / OrangeFox / Kernel Flasher).
* **Enterprise Networking & Battery Optimization:** Google BBR TCP congestion control, battery-optimized interactive CPU governor (idle @ 480 MHz), and stripped OASES/BFM telemetry for Android 8 through Android 14+ GSIs.

---

## 📖 Technical Documentation & Engineering Post-Mortem

* 📑 **[POSTMORTEM.md](POSTMORTEM.md):** The comprehensive post-mortem detailing all 12 critical errors, hardware traps (Fastboot partition split, BCB recovery loops, SELinux `pmalloc` crashes, `schedutil` battery drain), and empirical solutions discovered during Kirin 659 development.
* 🛠️ **[KIRIN659_SURVIVAL_GUIDE.md](docs/KIRIN659_SURVIVAL_GUIDE.md):** The authoritative technical architecture manual, covering memory offsets, partition structures, AnyKernel3 configs, and AI agent invariants.

---

## 📱 Device Compatibility

Tested and confirmed on **Huawei P20 Lite (`ANE-LX1` / `ANE-L21`)** running **Iceows Android 11 GSI (`treble_arm64_bvZ`)**. Fully compatible with all Hi6250 platforms:

| Model Codename | Marketing Name | Platform / SoC |
| :--- | :--- | :--- |
| **`Anne` / `ANE-xxx`** | Huawei P20 Lite / Nova 3e | Kirin 659 (Hi6250) |
| **`Leland` / `LLD-xxx`** | Honor 9 Lite | Kirin 659 (Hi6250) |
| **`Rhone` / `RNE-xxx`** | Huawei Mate 10 Lite / Nova 2i | Kirin 659 (Hi6250) |
| **`Bond` / `BND-xxx`** | Honor 7X | Kirin 659 (Hi6250) |
| **`Prague` / `PRA-xxx`** | Huawei P8 Lite 2017 / Honor 8 Lite | Kirin 655 (Hi6250) |
| **`Warsaw` / `WAS-xxx`** | Huawei P10 Lite | Kirin 658 (Hi6250) |

---

## ☁️ Zero-Bloat Cloud CI/CD: Automated GitHub Builds

> [!TIP]
> **No Local Build Environment Required:** Compiling Linux kernels locally requires 8+ GB of disk space (toolchain + intermediate `.o` object tree). You do **NOT** need to build locally.

Every push or manual dispatch triggers the **GitHub Actions Automated Pipeline**:
1. Automatically sets up the validated ARM GCC 8.3 toolchain in the cloud.
2. Compiles `phenix_defconfig` with `-j$(nproc)` in ~4 minutes.
3. Packages both `permissive` and `enforcing` boot images with Kirin 659 memory offsets (`--base 0x00478000`).
4. Bundles the latest matching **KernelSU-Next v3.4.2 Manager APK** and flasher scripts into a flashable `.zip` artifact.

👉 **To trigger a build:** Go to the [Actions tab](https://github.com/qsardor/android_kernel_huawei_hi6250/actions) $
ightarrow$ **Build Phenix Kernel (Hi6250)** $
ightarrow$ **Run workflow**.

---

## ⚠️ Critical Flashing Instructions (Read Before Flashing)

> [!CAUTION]
> **NEVER FLASH VIA TWRP TERMINAL (`dd`) OR RECOVERY:**
> TWRP on Kirin 659 has broken reboot handlers and cannot clear the Bootloader Control Block (BCB). Flashing via `dd` directly to `/dev/block/.../by-name/kernel` bypasses bootloader state registration and traps the phone in a permanent **eRecovery (`4.9.148`) / TWRP loop**.
> 
> **You MUST flash strictly via Fastboot Mode to the `kernel` partition.**

### 1. Enter Fastboot Mode (Hardware Key Combo)
1. Disconnect the USB cable.
2. Power off the phone completely (hold Power for 10 seconds).
3. **Press and HOLD `Volume Down`**.
4. While holding `Volume Down`, **plug the USB cable into your PC**.
5. The phone will vibrate and show the white **FASTBOOT & RESCUE MODE** screen.

### 2. Flash Kernel Image
```bash
# Windows (Automated)
flash.bat

# Linux / WSL / macOS
fastboot flash kernel Phenix_KSU-permissive-*.img
fastboot reboot
```

---

## 🧠 KernelSU-Next v3.4.2 Architecture

### 1. UAPI 5 & The ioctl 98 / 99 Handshake
KernelSU-Next Manager `v3.4.2` introduces `managerUAPIVersion = 5`. If the kernel reports `kernelUAPIVersion < 5`, the Manager shows a red *"Kernel update required"* banner.
In our kernel tree (`drivers/kernelsu/supercall/dispatch.c` and `include/uapi/supercall.h`):
* `KERNEL_SU_UAPI_VERSION` is aligned to **`5`**.
* Added ioctl `98` (`KSU_IOCTL_GET_HOOK_MODE`): returns `"Manual"`.
* Added ioctl `99` (`KSU_IOCTL_GET_VERSION_TAG`): returns `"v3.4.2"`.

This results in a clean, fully verified status card:
* **Status:** `😊 Working`
* **Badge:** `BUILT-IN (LEGACY)`
* **Version:** `v3.4.2 (33355-5)`
* **Hook mode:** `Manual`

### 2. Metamodules & OverlayFS
The kernel includes full `CONFIG_OVERLAY_FS=y` support. Installing **Hybrid Mount** replaces fragile Magisk Magic Mount with native kernel OverlayFS, ensuring seamless system module replacement without bootloops.

### 💡 Treble GSI Superuser Compatibility Note
Phhusson-based Treble GSIs (Iceows, AndyCGYan, Lineage GSI) place PHH `su` at `/system/xbin/su`, while KernelSU's `sucompat` layer hooks `/system/bin/su`. To enable KernelSU root for all third-party apps:
```bash
adb shell "su -c 'mount -o remount,rw / && ln -sf /system/bin/sh /system/bin/su'"
```
*(See [Section 6 of the Survival Guide](./docs/KIRIN659_SURVIVAL_GUIDE.md#6-gsi-treble-superuser-routing--app-root-compatibility) for technical breakdown).*

---

## ⚡ Quick Start: Local Build (Optional)

```bash
git clone https://github.com/qsardor/android_kernel_huawei_hi6250.git
cd android_kernel_huawei_hi6250
chmod +x build.sh
./build.sh
```

To clean up intermediate build objects and reclaim ~7 GB disk space:
```bash
rm -rf out/
```

---

## 🛡️ Recovery & Rollback

If you ever need to restore stock firmware:
1. Hold `Volume Down` and plug in USB to enter Fastboot Mode.
2. Restore your stock backup:
   ```bash
   fastboot flash kernel stock_kernel_backup.img
   fastboot reboot
   ```

---

## 📖 In-Depth Documentation

For the full architectural deep dive, bootloop autopsy, and recovery runbook:
* **[HiSilicon Kirin 659 Master Architecture & Engineering Guide](./docs/KIRIN659_SURVIVAL_GUIDE.md)**: Exhaustive breakdown of Huawei's dual-kernel partition layout, KernelSU-Next v3.4.2 implementation, stripped hardware bloat, emergency recovery, and strict AI Agent invariants.

---

## 👤 Credits & Authorship

Created by Antigravity & Q.S@RDOR.

Licensed under the **GNU General Public License v2 (GPL-2.0)**.
