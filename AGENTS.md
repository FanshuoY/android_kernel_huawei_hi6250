# AGENTS.md — HiSilicon Kirin 659 (`hi6250`) Kernel Engineering Instructions

> **Created by Antigravity & Q.S@RDOR**

This repository builds **Linux 4.9.337-Phenix** with in-tree **KernelSU-Next v3.4.2 (`33355`, UAPI 5)** and **SusFS v1.5.5** for Huawei Kirin 659 (`hi6250`) devices.

---

## 1. Repository Map

| Path | Purpose |
| :--- | :--- |
| `arch/arm64/configs/phenix_defconfig` | Canonical kernel configuration (`interactive` default, BBR default, BFM/OASES disabled, KSU + SusFS enabled). |
| `drivers/kernelsu/` | In-tree KernelSU-Next v3.4.2 (`KERNEL_SU_UAPI_VERSION=5`, manual LSM hooks, ioctls 98 & 99). |
| `fs/susfs.c` & `include/linux/susfs*.h` | SusFS v1.5.5 non-GKI Linux 4.9 backport (`prctl(0xDEADBEEF)` bridge). |
| `drivers/connectivity/hisi/platform/pm/plat_pm_wlan.c` | Hi1102 Wi-Fi PM driver (wakelock `OAL_IO_PRINT` spam silenced at lines 752, 1174, 1442). |
| `scripts/fetch-latest-wireguard.sh` | Fetches WireGuard compat source with automatic GitHub mirror fallback when `git.zx2c4.com` resets. |
| `build.sh` | Reproducible local builder (`Image.gz`, `mkbootimg`, AnyKernel3 zip, Fastboot flashers). |
| `tools/anykernel3/anykernel.sh` | AnyKernel3 configuration targeting `/dev/block/bootdevice/by-name/kernel`. |
| `tools/flasher/` | `flash.sh` & `flash.bat` Fastboot flashers targeting `kernel` (never `boot`). |
| `tools/service.d/` | Production `/data/adb/service.d/` boot scripts (`01_zram_bbr.sh`, `02_wireless_adb.sh`). |
| `tools/diagnostics/` | Empirical verification tools (`verify_device.sh`, `test_susfs_real.c`). |
| `POSTMORTEM.md` | Empirical post-mortem of all hardware traps, mistakes, and verified solutions. |
| `docs/KIRIN659_SURVIVAL_GUIDE.md` | Full Kirin 659 architecture & recovery runbook. |

---

## 2. Hard Invariants (Non-Negotiable)

1. **Partition Law:** Always flash to `kernel` (`fastboot flash kernel <img.img>`). NEVER flash to `boot` and NEVER `dd` from TWRP (breaks `misc` BCB and causes eRecovery loops).
2. **SELinux `pmalloc` Law:** Kirin 659 allocates SELinux tables in `pmalloc(selinux_pool)`. NEVER enable `CONFIG_KSU_KPROBES_HOOK` or call `krealloc`/`kvfree` on SELinux policy structures. Keep `CONFIG_KSU_MANUAL_HOOK=y`.
3. **CPU Governor Law:** Keep `CONFIG_CPU_FREQ_DEFAULT_GOV_INTERACTIVE=y`. `schedutil` triggers `SCHED_CPUFREQ_RT_DL` max-clock locking (1.71 GHz / 2.36 GHz) on Android 11+ Treble GSIs and drains the battery even on USB power.
4. **Telemetry & Flash Wear Ban:** Keep `CONFIG_HUAWEI_BFM`, `CONFIG_HW_BFMR_HISI`, `CONFIG_USE_BOOTFAIL_RECOVERY_SOLUTION`, and `CONFIG_OASES` disabled, and keep Wi-Fi wakelock `OAL_IO_PRINT` silenced in `plat_pm_wlan.c`.
5. **Dual-Track Live-Test Mandate:** Never push untested kernel or defconfig changes to `main`. Compile locally via `./build.sh`, flash via Fastboot to physical hardware, run `tools/diagnostics/verify_device.sh`, and only push after hardware verification passes.
6. **Engine-First Scope:** Deliver a clean, bug-free kernel engine. Userspace tweaks belong in KernelSU modules or `/data/adb/service.d/`, not kernel bloat.
