# android_kernel_huawei_hi6250

Linux 4.9.337-Phenix kernel with **SukiSU Nova** for Huawei Kirin 659 / Hi6250 devices.

[![Build](https://github.com/FanshuoY/android_kernel_huawei_hi6250/actions/workflows/main.yml/badge.svg)](https://github.com/FanshuoY/android_kernel_huawei_hi6250/actions/workflows/main.yml)
[![SukiSU](https://img.shields.io/badge/SukiSU-Nova%20v3.0.0%20(30007)-blue.svg)](https://github.com/SukiSU-Nova/SukiSU-Nova)
[![Non-GKI](https://img.shields.io/badge/Kernel-Non--GKI%20Linux%204.9.337-orange.svg)]()
[![SUSFS](https://img.shields.io/badge/SUSFS-not%20included-lightgrey.svg)]()
[![AnyKernel3](https://img.shields.io/badge/Recovery-AnyKernel3-red.svg)]()
[![License](https://img.shields.io/badge/License-GPL%20v2-green.svg)](LICENSE)

---

## What this is

This is the **SukiSU Nova mainline** of the Phenix Hi6250 kernel. It replaces the previous KernelSU-Next integration completely.

The kernel source stays in this repository. The SukiSU kernel module is fetched and patched at build time by [`scripts/integrate-sukisu.sh`](scripts/integrate-sukisu.sh), so the repository does not vendor a second root implementation. The integration is pinned through [`scripts/sukisu.env`](scripts/sukisu.env) and can be overridden per build.

Key points:

- **Root:** SukiSU Nova, non-GKI, Huawei 4.9 compatible.
- **SELinux:** LSM security hooks (`CONFIG_KSU_LSM_SECURITY_HOOKS=y`), with the Huawei `pmalloc` / `ebitmap_init` compatibility patch.
- **SUSFS:** intentionally **not included**. It was removed to avoid extra kernel changes and performance overhead on this aging platform.
- **Default image:** `enforcing`. A `permissive` image is still built for rescue and first-boot diagnostics.
- **Manager:** SukiSU Nova `v3.0.0` (`com.sukisu.nova`). The old KernelSU-Next manager is not compatible.
- **Packaging:** Fastboot image, AnyKernel3 recovery zip, full release zip, and SHA256 checksums.

---

## Why SukiSU instead of KernelSU-Next

KernelSU-Next v3.4.x is designed around GKI-era hooks and its own UAPI handshake. On Huawei Kirin 659 Linux 4.9, that path requires an increasing amount of compatibility code around SELinux `pmalloc`, `type_attr_map`, and manager version reporting.

SukiSU Nova is a better fit for this tree:

- It supports non-GKI 4.4+ kernels.
- It has a smaller manager/kernel surface than the previous UAPI 5 / ioctl 98/99 stack.
- The Huawei SELinux compatibility patch is limited to `sepolicy.c` and the `execve` hook.
- The resulting image has been tested on real hardware in both **enforcing** and **permissive** modes.

SUSFS is deliberately omitted. The previous 1.5.5 backport depended on newer VFS/UAPI behavior, and the extra hooks were not worth the performance and maintenance cost on a Kirin 659 device.

---

## Device compatibility

Tested on **Huawei P20 Lite (`ANE-LX1` / `ANE-L21`)** with an Android 11 Treble GSI. The kernel targets the Hi6250 family:

| Model codename | Marketing name | Platform |
| :--- | :--- | :--- |
| `Anne` / `ANE-xxx` | Huawei P20 Lite / Nova 3e | Kirin 659 (Hi6250) |
| `Leland` / `LLD-xxx` | Honor 9 Lite | Kirin 659 (Hi6250) |
| `Rhone` / `RNE-xxx` | Huawei Mate 10 Lite / Nova 2i | Kirin 659 (Hi6250) |
| `Bond` / `BND-xxx` | Honor 7X | Kirin 659 (Hi6250) |
| `Prague` / `PRA-xxx` | Huawei P8 Lite 2017 / Honor 8 Lite | Kirin 655 (Hi6250) |
| `Warsaw` / `WAS-xxx` | Huawei P10 Lite | Kirin 658 (Hi6250) |

Do not flash a Hi6250 image on a different platform.

---

## GitHub Actions builds

Every push to `main` or manual dispatch runs [`.github/workflows/main.yml`](.github/workflows/main.yml):

1. Sets up ARM GCC 8.3.
2. Runs `scripts/integrate-sukisu.sh` to fetch and patch SukiSU Nova.
3. Builds `phenix_defconfig`.
4. Packages `permissive` and `enforcing` images with the Kirin 659 offsets.
5. Adds the matching SukiSU Nova manager APK.
6. Produces a full release zip, a standalone permissive image, a standalone enforcing image, and an AnyKernel3 zip.

Typical cold build time is around 12 minutes; cached builds are faster.

### Manual dispatch inputs

- `sukisu_ref` — optional SukiSU branch, tag, or commit. Empty uses `scripts/sukisu.env`.
- `make_release` — publish the result as a GitHub Release.

### Artifact names

- `Phenix_SukiSU-<manager>-<date>-FullPackage`
- `Phenix_SukiSU-permissive-<date>`
- `Phenix_SukiSU-enforcing-<date>`
- `Phenix_SukiSU-<manager>-<date>-AnyKernel3`

The full package contains both SELinux variants, the manager APK, flasher scripts, and `SHA256SUMS.txt`.

---

## Flashing

> [!CAUTION]
> **Flash only the `kernel` partition, and only through Fastboot.**
>
> Kirin 659 keeps kernel and ramdisk in separate partitions. Flashing `boot` or writing the kernel with `dd` from TWRP can corrupt the BCB state and leave the device in an eRecovery/TWRP loop.

### 1. Enter Fastboot

1. Power off the phone completely.
2. Hold **Volume Down**.
3. Plug in the USB cable.
4. Wait for the white **FASTBOOT & RESCUE MODE** screen.

### 2. Back up the current kernel

```bash
fastboot getvar current-slot
fastboot flash kernel stock_kernel_backup.img   # only when restoring
```

Keep a known-good stock or previously working kernel image before testing a new build.

### 3. Flash SukiSU

```bash
# Recommended daily image
fastboot flash kernel Phenix_SukiSU-enforcing-*.img
fastboot reboot

# Rescue / first-boot diagnostics only
fastboot flash kernel Phenix_SukiSU-permissive-*.img
fastboot reboot
```

The included `tools/flasher/flash.sh` and `flash.bat` prefer the enforcing image by default. Pass an image path as the first argument to override it.

### 4. Install the manager

Install the `SukiSU_Nova_v3.0.0_35000-arm64-v8a.apk` from the full package.

Do **not** install the old KernelSU-Next manager. It uses a different package name and signature.

---

## Local build

The build script downloads the toolchain, integrates SukiSU, compiles the kernel, and packages the images.

```bash
git clone https://github.com/FanshuoY/android_kernel_huawei_hi6250.git
cd android_kernel_huawei_hi6250
chmod +x build.sh scripts/integrate-sukisu.sh
./build.sh
```

Fast local test build (permissive image only):

```bash
./build.sh --fast
```

Useful options:

```text
-f, --fast       incremental permissive-only build
-c, --clean      remove out/ before building
-d, --defconfig  regenerate out/.config from phenix_defconfig
-h, --help       show help
```

The build script calls `scripts/integrate-sukisu.sh` automatically. To integrate manually:

```bash
./scripts/integrate-sukisu.sh
```

To clean generated files:

```bash
rm -rf out/ out_images/ KernelSU/
```

---

## Updating the kernel or SukiSU

See [`docs/UPDATING.md`](docs/UPDATING.md) for the full procedure.

Short version:

- **SukiSU update:** change `SUKISU_REF`, `SUKISU_MANAGER_VERSION`, `SUKISU_MANAGER_APK`, and `SUKISU_MANAGER_URL` in `scripts/sukisu.env`, then run `./scripts/integrate-sukisu.sh` and a test build.
- **Kernel upstream update:** add the upstream tree as a remote, merge it into `main`, resolve conflicts while preserving the Huawei/Kirin patches, then build and test on hardware.
- **Version pinning:** keep the tested SukiSU commit and manager APK version together. A kernel built from a new SukiSU branch may require a newer manager.

The old KernelSU-Next mainline is preserved as the `legacy-kernelsu-next` tag for rollback. It is not part of the current tree.

---

## Recovery

If the device does not boot:

1. Enter Fastboot with **Volume Down + USB**.
2. Flash the last known-good kernel:
   ```bash
   fastboot flash kernel stock_kernel_backup.img
   fastboot reboot
   ```
3. If the device is stuck in recovery, clear the BCB from TWRP/ADB:
   ```bash
   dd if=/dev/zero of=/dev/block/bootdevice/by-name/misc bs=2048 count=1
   reboot
   ```

Do not use `fastboot flash boot` on this platform.

---

## Documentation

- [`POSTMORTEM.md`](POSTMORTEM.md) — hardware traps, SELinux `pmalloc`, partition layout, battery drain, and the lessons learned from the Kirin 659 bring-up.
- [`docs/KIRIN659_SURVIVAL_GUIDE.md`](docs/KIRIN659_SURVIVAL_GUIDE.md) — architecture, recovery runbook, build pipeline, and agent invariants.
- [`docs/UPDATING.md`](docs/UPDATING.md) — how to update the kernel upstream and SukiSU safely.

---

## Credits

Original Kirin 659 kernel work by Antigravity & Q.S@RDOR. SukiSU Nova integration and repository cleanup by FanshuoY.

Licensed under the **GNU General Public License v2 (GPL-2.0)**.
