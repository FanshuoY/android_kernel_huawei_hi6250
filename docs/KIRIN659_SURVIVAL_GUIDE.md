# HiSilicon Kirin 659 (Hi6250) Master Architecture & Engineering Guide
### Unified Hardware Runbook, KernelSU-Next v3.4.2 Integration, Telemetry Stripping, and AI Agent Invariants

> **Architected and Engineered by Q.S@RDOR & Antigravity.**  
> **Platform:** HiSilicon Kirin 659 / Hi6250 (`ARM64` / `aarch64`)  
> **Target Devices:** Huawei P20 Lite (`ANE-LX1`/`ANE-L21`), Honor 9 Lite (`LLD`), Mate 10 Lite (`RNE`), Honor 7X (`BND`), P8 Lite 2017 (`PRA`), P10 Lite (`WAS`)  
> **OS Compatibility:** Android 8.0 (EMUI 8) through Android 14+ Treble GSIs (AOSP, LineageOS, Iceows)

---

## 📌 Executive Summary

Developing custom kernels and maintaining modern root architectures on Huawei HiSilicon hardware is notoriously hostile. Standard Android conventions (Qualcomm / MediaTek) fail on Kirin due to proprietary bootloader invariants, split partitions, non-standard memory allocators (`pmalloc`), and aggressive watchdog timers.

This unified document is the **single authoritative master guide** for human systems engineers and AI coding assistants alike. It consolidates the complete hardware post-mortem, undocumented bug fixes, KernelSU-Next v3.4.2 implementation, emergency recovery runbooks, and strict operational invariants.

---

## 🏗️ 1. The Partition Architecture Trap (`kernel` vs `boot`)

### 1.1 The Kirin Partition Layout
On standard Android devices, the kernel and initial ramdisk are combined into a single `boot.img` and flashed to `/dev/block/.../by-name/boot`.
**Huawei EMUI completely abandons this standard:**
* **`kernel`** (`/dev/block/platform/hi_mci.0/by-name/kernel`, pointing to `mmcblk0p31`): Holds the pure `Image.gz` binary and the `mkbootimg` header.
* **`ramdisk`** (`/dev/block/platform/hi_mci.0/by-name/ramdisk`): Holds the root filesystem and `init`.
* **`recovery_ramdisk`** (`mmcblk0p33`): Holds standard EMUI stock recovery.
* **`erecovery_ramdisk`** (`mmcblk0p29`): Holds Huawei Emergency Recovery (triggered when USB is connected).

### 1.2 The Fatal Fastboot Mistake
```bash
# ❌ WRONG! Will soft-brick device into eRecovery loop:
fastboot flash boot your_kernel.img

# ✅ CORRECT! Kirin 659 kernel partition mandate:
fastboot flash kernel your_kernel.img
fastboot reboot
```

### 1.3 How to Dual-Boot Recovery (TWRP & Stock)
Because Huawei provides separate `recovery_ramdisk` and `erecovery_ramdisk` partitions:
1. Flash TWRP to `erecovery_ramdisk`:
   ```bash
   fastboot flash erecovery_ramdisk twrp.img
   ```
2. **To boot TWRP:** Keep USB plugged into PC, hold `Volume Up` + `Power`.
3. **To boot Stock Recovery:** Unplug USB, hold `Volume Up` + `Power`.

---

## ⚠️ 2. The TWRP & Bootloader Control Block (BCB) Trap

### 2.1 The Flashing Terminal Myth
Never attempt to flash a new kernel from inside TWRP terminal using `dd`:
```bash
# ❌ FATAL! Corrupts bootloader state:
dd if=Phenix_KSU.img of=/dev/block/platform/hi_mci.0/by-name/kernel
```
**Why it fails:**
* Huawei's bootloader reads command structures from the **`misc` partition** (Bootloader Control Block / BCB).
* When entering recovery, the bootloader flags the device for recovery boot. TWRP on Kirin 659 lacks the proprietary Huawei reboot handlers needed to clear this flag in `/dev/block/bootdevice/by-name/misc`.
* Direct `dd` writes bypass bootloader state registration, trapping the phone in a permanent **eRecovery (`4.9.148`) / TWRP loop**.
* **Rule:** Kernels MUST be flashed strictly via Fastboot Mode from the host PC.

### 2.2 Recovering from a Stuck Recovery Loop
If the phone is stuck in a TWRP/eRecovery loop:
```bash
# Clear the stuck BCB flag in the misc partition:
adb shell "dd if=/dev/zero of=/dev/block/bootdevice/by-name/misc bs=2048 count=1 && sync"
adb reboot
```

---

## 🧠 3. SELinux `pmalloc` & LSM Manual Hooking Architecture

### 3.1 Why Upstream Generic KernelSU v3.4.0+ Panics on Kirin
Upstream generic KernelSU relies on GKI tracepoints and dynamic kprobes. On Kirin 659 Linux 4.9:
1. **Zero GKI Tracepoints:** Linux 4.9 does not have Google GKI tracepoints (`android_rvh_arm64_serror`, etc.).
2. **Kprobe Memory Corruption:** Huawei Kirin SELinux policy tables (`type_attr_map`) live in a proprietary pre-allocated memory pool called **`pmalloc(selinux_pool)`**.
3. Generic upstream code that hooks `do_execveat_common` and uses standard `krealloc` or `kvfree` on these structures causes instant heap corruption:
   ```text
   init: cannot execve('/vendor/bin/teecd'): Permission denied
   kernel BUG at mm/slab.c:... (or silent watchdog reset)
   ```

### 3.2 The Ultra-Legacy LSM Manual Hooking Solution
This kernel uses downstream **Ultra-Legacy LSM Hooking** (`CONFIG_KSU_MANUAL_HOOK=y`):
* Directly intercepts `ops->bprm_set_creds` and `ops->file_permission` in the active LSM table.
* Injects KernelSU rules **only after** second-stage init successfully loads `plat_sepolicy.cil`.
* Adapts `ebitmap_init` in `drivers/kernelsu/core/sepolicy.c` to accept Huawei's required second parameter:
  ```c
  // Upstream KernelSU (Crashes on Huawei):
  ebitmap_init(&db->type_attr_map[value - 1]);

  // Huawei EMUI Fix:
  ebitmap_init(&db->type_attr_map[value - 1], 0);
  ```

---

## 💎 4. KernelSU-Next v3.4.2 & UAPI 5 Implementation

### 4.1 The UAPI 5 Handshake & Version Tag ioctl
KernelSU-Next Manager `v3.4.2` introduces `managerUAPIVersion = 5`. If the kernel returns `kernelUAPIVersion < 5`, the Manager displays a red *"Kernel update required"* banner.

In this kernel tree:
* **`drivers/kernelsu/include/uapi/supercall.h`:**
  ```c
  #define KERNEL_SU_UAPI_VERSION 5
  #define EVENT_SERVICES 4

  #define KSU_IOCTL_GET_HOOK_MODE _IOC(_IOC_READ, 'K', 98, sizeof(struct ksu_get_hook_mode_cmd))
  #define KSU_IOCTL_GET_VERSION_TAG _IOC(_IOC_READ, 'K', 99, sizeof(struct ksu_get_version_tag_cmd))
  ```
* **`drivers/kernelsu/supercall/dispatch.c`:**
  - Implements ioctl `98` (`KSU_IOCTL_GET_HOOK_MODE`): returns `"Manual"`.
  - Implements ioctl `99` (`KSU_IOCTL_GET_VERSION_TAG`): returns `"v3.4.2"`.

This results in a 100% verified status card in the Manager app:
* **Status:** `😊 Working`
* **Badge:** `BUILT-IN (LEGACY)`
* **Version:** `v3.4.2 (33355-5)`
* **Hook mode:** `Manual`

### 4.2 KernelSU Keystore Signature Matching
In `drivers/kernelsu/manager/apk_sign.c`, upstream checks Weishu's official signature. KernelSU-Next uses its independent keystore:
* **Size:** `0x3e6`
* **SHA256:** `79e590113c4c4c0c222978e413a5faa801666957b1212a328e46c00c69821bf7`
In `drivers/kernelsu/Makefile`:
```makefile
CFLAGS_ksu.o += -DKSU_VERSION=33355
KSU_EXPECTED_SIZE := 0x3e6
KSU_EXPECTED_HASH := 79e590113c4c4c0c222978e413a5faa801666957b1212a328e46c00c69821bf7
```

### 4.3 Metamodules & OverlayFS Integration
The kernel tree natively compiles with `CONFIG_OVERLAY_FS=y`. Installing **Hybrid Mount** replaces fragile Magisk Magic Mount (slow loop/bind mounts) with native kernel OverlayFS, guaranteeing seamless module mounting without bootloops.

### 4.4 SusFS 1.5.5 Integration & System Call Bridge
This kernel integrates **SusFS 1.5.5** alongside KernelSU-Next v3.4.2 to provide ring-0 kernel-level path and mount isolation:
* **Syscall Hooking:** Leverages the manual syscall and VFS hook bridge (`ksu_susfs`) in Linux 4.9.
* **Prctl Bridge (`0xDEADBEEF`):** Userland control and status checks query `prctl(0xDEADBEEF, ...)` which responds with magic signature `0x55534653` (`USFS`).
* **Empirical Stability:** Verified under multi-threaded stress tests (20 concurrent root + prctl queries, 50 rapid hide/unhide iterations) with 0 slab memory leakage and 0 deadlocks.

---

## 🔍 5. Undocumented Hardware Bugs Discovered & Stripped

During exhaustive live profiling of running Kirin 659 hardware, four hidden flaws were identified and surgically eliminated:

### 5.1 The Wi-Fi Wakelock Printk Storm (`drivers/connectivity/hisi/`)
* **The Bug:** In `drivers/connectivity/hisi/platform/pm/plat_pm_wlan.c`, debug print statements were left active:
  ```c
  OAL_IO_PRINT("wifi wakeup cmd send,wakelock cnt %lu\n", ...);
  OAL_IO_PRINT("wifi sleep cmd send ,wakelock cnt %lu\n", ...);
  ```
* **The Impact:** Every background beacon or network packet caused the Wi-Fi chip to wake the CPU, lock the console, and log to `dmesg`. Over **140 wakeups occurred in 3 minutes**, destroying standby battery life.
* **The Fix:** Silenced in lines 752, 1174, and 1442.

### 5.2 Huawei OASES Anti-Root Inline Hooking Bloat (`drivers/oases/`)
* **The Bug:** `CONFIG_OASES=y` was compiled into stock kernels.
* **What it does:** OASES is Baidu/Huawei's dynamic kernel patching framework that places static PLTs in kernel text and injects inline hooks into system calls.
* **The Conflict:** Running OASES alongside KernelSU creates race conditions where two ring-0 frameworks concurrently hook syscalls.
* **The Fix:** Completely stripped `CONFIG_OASES`, `CONFIG_OASES_SIGNATURE_SUPPORT`, and `CONFIG_OASES_STATIC_PLTS`.

### 5.3 The eMMC Flash Wear Loop (`CONFIG_HUAWEI_BFM`)
* **The Bug:** Huawei's Boot Fail Monitor (`hw_bfm`) expects proprietary EMUI daemons to report boot success.
* **The Impact:** On clean AOSP Treble GSIs, these daemons do not exist. The kernel assumes boot failure and continuously logs error dumps to `/dev/block/.../bootfail_info`, degrading eMMC flash health.
* **The Fix:** Disabled `CONFIG_HUAWEI_BFM`, `CONFIG_HW_BFMR_HISI`, and `CONFIG_USE_BOOTFAIL_RECOVERY_SOLUTION` in `phenix_defconfig` (all three must be unset to prevent `bfm_process_upp` from writing `/splash2/reliability/boot_fail/`).

### 5.4 2GB LZ4 ZRAM Optimization
Stock GSIs run without swap (`cat /proc/swaps` ->
ightarrow-> 0 kB). On 3GB/4GB Kirin devices, Android 11+ Low Memory Killer aggressively kills background apps. Initializing 2GB LZ4 ZRAM eliminates LMK thrashing:
```bash
echo lz4 > /sys/block/zram0/comp_algorithm
echo 2147483648 > /sys/block/zram0/disksize
mkswap /dev/block/zram0
swapon /dev/block/zram0
```

### 5.5 The Fatal Battery Drain Bug: `schedutil` Governor & RT DL Flag Locking
* **The Bug:** Android 11 Treble GSIs continuously post real-time tasks (`SCHED_FIFO` / `SCHED_RR`) via Wi-Fi HAL (`wifi@1.1-service`), `wificond`, and battery status polling.
* **The Kernel Mechanism:** In `kernel/sched/cpufreq_schedutil.c:183`:
  ```c
  if (flags & SCHED_CPUFREQ_RT_DL)
      return max_freq;
  ```
  On Kirin 659 Linux 4.9, `sugov_next_freq_shared()` immediately jumps to the maximum cluster frequency whenever any RT task wakes up.
* **The Impact:** Because background timers fire every few milliseconds, both the LITTLE cluster (cores 0-3) and the BIG cluster (cores 4-7) were permanently locked at maximum clock rates (1.71 GHz and 2.36 GHz respectively) 100% of the time. The device drew **600–800 mA continuous idle current**, draining the battery even while connected to a standard 500 mA PC USB port!
* **Vendor PowerHAL Incompatibility:** Huawei proprietary PowerHAL relies on `/sys/devices/system/cpu/cpufreq/policy0/interactive/boostpulse` to boost cores on touch events, an interface not supported by `schedutil`.
* **The Fix:**
  1. Set `CONFIG_CPU_FREQ_DEFAULT_GOV_INTERACTIVE=y` in `arch/arm64/configs/phenix_defconfig`.
  2. Configured `/data/adb/service.d/01_zram_bbr.sh` to enforce `interactive` on all cores.
  3. Result: Cores immediately scale down to 480 MHz (LITTLE) and 1402 MHz (BIG) during idle, slashing idle current to 50–100 mA and enabling positive charging (+335 to +484 mA).

---

## 🚀 6. Performance: CPU Governor Mandate (`interactive`) & Google BBR TCP

### 6.1 CPU Governor Mandate (`interactive` over `schedutil`)
While modern GKI kernels utilize `schedutil`, on Kirin 659 Linux 4.9.337 `schedutil` suffers from the RT DL frequency jump bug (locking cores at 1.71 GHz / 2.36 GHz) and lacks Huawei PowerHAL `boostpulse` support.
* **Mandatory Governor:** `interactive` is strictly enforced as the default governor on both clusters:
  ```ini
  CONFIG_CPU_FREQ_DEFAULT_GOV_INTERACTIVE=y
  CONFIG_CPU_FREQ_GOV_INTERACTIVE=y
  ```
* Allows the LITTLE cluster to idle at 480 MHz and the big cluster at 1402 MHz, with smooth ramp-up to 2.36 GHz upon user touch interaction.

### 6.2 Google BBR TCP Congestion Control
* In `phenix_defconfig`:
  ```ini
  CONFIG_TCP_CONG_BBR=y
  CONFIG_DEFAULT_TCP_CONG="bbr"
  ```
* BBR models real-time bandwidth and min-RTT, eliminating bufferbloat on lossy Wi-Fi and mobile networks.

---

## 💡 7. GSI Treble Superuser Routing (`su -> sh`)

Phhusson-based Treble GSIs (Iceows, AndyCGYan, Lineage GSI) place PHH `su` at `/system/xbin/su`, while KernelSU's `sucompat` layer hooks `/system/bin/su`.
In `drivers/kernelsu/feature/sucompat.c`, execution always branches to `no_ksud:`, routing `su` directly to `/system/bin/sh` with root credentials (`escape_with_root_profile`).
To ensure all third-party apps recognize root across any GSI:
```bash
adb shell "su -c 'mount -o remount,rw / && ln -sf /system/bin/sh /system/bin/su'"
```

---

## 🛠️ 8. Cloud CI/CD & Local Build Pipeline

### 8.1 Dual-Track Build Pipeline (Local Verification + Cloud CI)
Following Axiom 21 (The Live-Test Mandate), code is compiled and tested locally on connected hardware before any remote push. Once verified, GitHub Actions (`.github/workflows/main.yml`) provides reproducible cloud releases:
* Generates standalone Fastboot images (`Phenix_KSU-permissive.img`, `Phenix_KSU-v3.4.2-FullPackage.img`).
* Generates TWRP / OrangeFox recovery flashable zips via **AnyKernel3** targeting `/dev/block/bootdevice/by-name/kernel`.
* ARM GCC 8.3 toolchain auto-cached via `actions/cache@v6`.
* `ccache` compiler caching reduces cloud build time to ~3 minutes.
* Assembles flashable permissive/enforcing boot images with exact Kirin offsets.
* Bundles matching KernelSU-Next Manager APK and SHA256 checksums into GitHub Releases.

### 8.2 On-Device Boot Services & Diagnostic Tools
Production boot scripts and empirical hardware verification tools are maintained in-tree:
* **`tools/service.d/01_zram_bbr.sh`:** Initializes 2GB LZ4 ZRAM, enforces `bbr`, and locks `interactive` governor on `cpu0` and `cpu4`.
* **`tools/service.d/02_wireless_adb.sh`:** Non-blocking persistent Wireless ADB (`5555`) after `sys.boot_completed=1`.
* **`tools/diagnostics/verify_device.sh`:** Live ADB verification harness checking boot completion, `interactive` idle scaling, `bbr`, KernelSU root (`uid=0`), and zero `bfm_process_upp` / Wi-Fi printk spam in `dmesg`.
* **`tools/diagnostics/test_susfs_real.c`:** Static ARM64 C harness verifying SusFS `v1.5.5` (`0xDEADBEEF` `prctl` bridge and `uname` spoofing).

### 8.3 Local Build Command Line (Optional)
```bash
git clone https://github.com/qsardor/android_kernel_huawei_hi6250.git
cd android_kernel_huawei_hi6250
chmod +x build.sh
./build.sh
```
**Exact Kirin 659 Memory Offsets:**
```bash
tools/mkbootimg --kernel out/arch/arm64/boot/Image.gz \
  --base 0x00478000 \
  --kernel_offset 0x00008000 \
  --ramdisk_offset 0x0ff88000 \
  --second_offset 0x00e88000 \
  --tags_offset 0x07988000 \
  --header_version 0 \
  --cmdline "loglevel=4 coherent_pool=512K page_tracker=on slub_min_objects=12 unmovable_isolate1=2:192M,3:224M,4:256M printktimer=0xfff0a000,0x534,0x538 buildvariant=user androidboot.selinux=permissive" \
  --output Phenix_KSU-permissive.img
```

---

## 🚑 9. Emergency Diagnostic Runbook (Ramoops & Rollback)

### 9.1 Extracting Kernel Panic Logs (Ramoops)
If the device experiences a kernel panic or unexpected reset:
```bash
adb shell "cat /sys/fs/pstore/console-ramoops" > last_kpanic.log
```

### 9.2 Fastboot Emergency Rollback
```bash
# 1. Enter Fastboot Mode: Unplug USB, power off, hold Volume Down, plug USB into PC.
# 2. Flash stock backup:
fastboot flash kernel stock_kernel_backup.img
fastboot reboot
```

---

## 🤖 10. AI Agent & Automated Assistant Protocol (Hard Invariants)

When assisting developers, compiling, or modifying this repository, AI coding assistants (Antigravity, Claude Code, Cursor, Copilot) **MUST strictly obey the following 6 laws**:

1. **The Partition Mandate:** ALWAYS flash to partition `kernel` (`fastboot flash kernel <image.img>`). NEVER advise flashing to `boot`.
2. **The Fastboot Mandate:** NEVER instruct users to flash via TWRP terminal `dd`. Doing so breaks the BCB and creates an eRecovery bootloop. Fastboot Mode is mandatory.
3. **LSM Manual Hooking Invariant:** Kirin 659 lacks GKI tracepoints. Do NOT enable `CONFIG_KPROBES` for KernelSU or try to backport generic upstream GKI hooks. LSM manual hooks (`ops->bprm_set_creds`, `ops->file_permission`) are the ONLY safe mechanism.
4. **The `pmalloc` Security Law:** SELinux tables reside in `pmalloc(selinux_pool)`. NEVER call `krealloc` or `kvfree` on security tables.
5. **UAPI 5 & Version Tag ioctl Mandate:** Keep `KERNEL_SU_UAPI_VERSION 5` and ioctls `98` (`Manual`) and `99` (`v3.4.2`) intact in `supercall.h` and `dispatch.c` to prevent manager update warnings.
6. **The Dual-Track & Anti-Premature-Push Mandate (Axioms 21-22):** NEVER push untested kernel code or configs directly to GitHub. Developers and AI assistants must compile locally (e.g. in WSL2), flash the resulting image directly to the physical Kirin 659 device via Fastboot (`fastboot flash kernel`), verify boot completion (`sys.boot_completed = 1`), test CPU frequency scaling and root concurrency, and only THEN commit and push to GitHub for cloud CI release packaging.

---

## 👤 Credits & Authorship

Created by Antigravity & Q.S@RDOR.

Licensed under the **GNU General Public License v2 (GPL-2.0)**.
