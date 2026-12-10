# AGENTS.md — HiSilicon Kirin 659 (`hi6250`) Kernel Engineering Instructions

This repository builds **Linux 4.9.337-Phenix** with **SukiSU Nova** (non-GKI) for Huawei Kirin 659 (`hi6250`) devices. SUSFS is intentionally not included.

---

## 1. Repository map

| Path | Purpose |
| :--- | :--- |
| `arch/arm64/configs/phenix_defconfig` | Canonical kernel configuration: `interactive` governor, BBR, BFM/OASES disabled, SukiSU LSM hooks, SUSFS disabled. |
| `scripts/integrate-sukisu.sh` | Fetches SukiSU at the configured ref, links it into `drivers/kernelsu`, applies the Huawei 4.9 SELinux and execve patches, and updates the defconfig. |
| `scripts/sukisu.env` | SukiSU repository, ref, manager version, APK name, and download URL. This is the version control point. |
| `KernelSU/` | Build-time checkout only. Ignored by Git; never commit it. |
| `drivers/kernelsu` | Build-time symlink to `KernelSU/kernel`. Ignored by Git; never commit it. |
| `build.sh` | Local builder: toolchain, SukiSU integration, kernel build, image packaging. |
| `.github/workflows/main.yml` | Cloud build and release pipeline for `main`. |
| `tools/anykernel3/anykernel.sh` | AnyKernel3 configuration targeting the `kernel` partition. |
| `tools/flasher/` | Fastboot flashers for the `kernel` partition. |
| `tools/service.d/` | On-device boot scripts (`01_zram_bbr.sh`, `02_wireless_adb.sh`). |
| `tools/diagnostics/` | Hardware verification helpers. |
| `POSTMORTEM.md` | Empirical record of hardware traps and fixes. |
| `docs/KIRIN659_SURVIVAL_GUIDE.md` | Architecture and recovery runbook. |
| `docs/UPDATING.md` | How to update the kernel upstream and SukiSU. |

The repository intentionally does **not** carry either KernelSU-Next or SukiSU kernel source in the tracked tree. SukiSU is fetched by the integration script; this keeps the kernel tree small and makes version updates explicit.

---

## 2. Hard invariants

1. **Partition law:** Always flash `kernel` (`fastboot flash kernel <img>`). Never flash `boot`, and never `dd` the kernel from TWRP. The `misc` BCB will trap the device in eRecovery/TWRP.
2. **SELinux `pmalloc` law:** Kirin 659 allocates SELinux policy tables in `pmalloc(selinux_pool)`. Never enable `CONFIG_KSU_KPROBES_HOOK` and never call `krealloc`/`kvfree` on SELinux policy structures.
3. **SukiSU hook law:** Use `CONFIG_KSU_LSM_SECURITY_HOOKS=y` and the existing LSM hooks. `CONFIG_KSU_MANUAL_HOOK` is not used by this tree. Keep the `sepolicy.c` compatibility patch (`type_attr_map`, `ebitmap_init(..., false)`) and the `fs/exec.c` `ksu_handle_execveat` hook.
4. **SUSFS law:** Do not enable `CONFIG_KSU_SUSFS`. SUSFS is not supported in this mainline; enabling it requires a separate UAPI port and a new hardware validation cycle.
5. **CPU governor law:** Keep `CONFIG_CPU_FREQ_DEFAULT_GOV_INTERACTIVE=y`. `schedutil` locks both clusters at maximum frequency on Android 11+ GSIs and destroys battery life.
6. **Telemetry/flash-wear law:** Keep `CONFIG_HUAWEI_BFM`, `CONFIG_HW_BFMR_HISI`, `CONFIG_USE_BOOTFAIL_RECOVERY_SOLUTION`, and `CONFIG_OASES` disabled. Keep the Wi-Fi `OAL_IO_PRINT` lines silenced in `plat_pm_wlan.c`.
7. **Dual-track test law:** Do not push untested kernel or defconfig changes to `main`. Build locally or in a branch workflow, flash via Fastboot, verify boot/root/SELinux on real hardware, then merge.
8. **Engine-first scope:** Keep the kernel engine clean. Userspace tweaks belong in SukiSU modules or `/data/adb/service.d/`, not in the kernel.

---

## 3. Version and build rules

- `scripts/sukisu.env` is the single source of truth for SukiSU:
  - `SUKISU_REPO`
  - `SUKISU_REF`
  - `SUKISU_MANAGER_VERSION`
  - `SUKISU_MANAGER_APK`
  - `SUKISU_MANAGER_URL`
- The manager APK and the kernel-side SukiSU version must be updated together.
- The integration script is idempotent. It may be run repeatedly; it must not duplicate `drivers/Makefile` or `drivers/Kconfig` entries.
- Never commit `KernelSU/`, `drivers/kernelsu` (the symlink), `out/`, `out_images/`, or downloaded APKs.
- Build artifacts are delivered through GitHub Actions. Do not commit binaries.

---

## 4. Pull request / commit expectations

- Keep changes scoped to the Kirin 659 kernel and its documentation.
- Preserve the existing hardware patches unless the change explicitly targets them.
- If you change SukiSU integration, update `docs/UPDATING.md` and `scripts/sukisu.env` in the same change.
- A successful cloud compile is not hardware validation. State clearly which tests were actually run.
