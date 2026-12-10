# Updating the kernel and SukiSU

This repository is designed to be updated without editing the build workflow every time.

## 1. SukiSU update

All SukiSU version data lives in [`scripts/sukisu.env`](../scripts/sukisu.env):

```bash
SUKISU_REPO="https://github.com/SukiSU-Nova/SukiSU-Nova.git"
SUKISU_REF="5a3ec4145059ed2c4f22c70a16a28a616e104c33"
SUKISU_DISPLAY="v3.0.0 (30007)"
SUKISU_MANAGER_VERSION="v3.0.0"
SUKISU_MANAGER_APK="SukiSU_Nova_v3.0.0_35000-arm64-v8a.apk"
SUKISU_MANAGER_URL="https://github.com/SukiSU-Nova/SukiSU-Nova/releases/download/v3.0.0/SukiSU_Nova_v3.0.0_35000-arm64-v8a-release.apk"
```

Steps:

1. Pick the new SukiSU branch, tag, or commit. Prefer a commit SHA for reproducible builds.
2. Update `SUKISU_REF` and `SUKISU_DISPLAY`.
3. Update `SUKISU_MANAGER_VERSION`, `SUKISU_MANAGER_APK`, and `SUKISU_MANAGER_URL` to the matching manager release.
4. Run the integration and a test build:

   ```bash
   ./scripts/integrate-sukisu.sh
   ./build.sh --fast
   ```

5. Check the compile log for the SukiSU version line:

   ```text
   -- SukiSU-Nova version: ...
   -- KernelSU Manager package name: com.sukisu.nova
   ```

6. Flash the permissive image first if the manager handshake is uncertain; switch to enforcing after the manager reports a working root.
7. Verify on hardware before merging to `main`:
   - boot completes;
   - SukiSU manager reports `Working`;
   - `su` grants root;
   - SELinux mode matches the image;
   - no new kernel panic or `avc: denied` storm.

If the update changes SukiSU's SELinux API, update the patch section in [`scripts/integrate-sukisu.sh`](../scripts/integrate-sukisu.sh). Do not silently drop the `type_attr_map` / `ebitmap_init` compatibility work.

To test a one-off ref from GitHub Actions, run the workflow manually and fill `sukisu_ref`. Leave it empty to use `scripts/sukisu.env`.

## 2. Kernel upstream update

The current tree is based on the community Hi6250 Linux 4.9.337 tree. Keep the upstream as a separate remote:

```bash
git remote add upstream https://github.com/qsardor/android_kernel_huawei_hi6250.git
git fetch upstream
git checkout main
git merge upstream/master
```

If the upstream uses `main`, merge that branch instead. Resolve conflicts while preserving the Huawei/Kirin patches listed in [`AGENTS.md`](../AGENTS.md):

- SELinux `pmalloc` handling;
- `interactive` governor and BBR defaults;
- BFM/OASES telemetry removal;
- Wi-Fi `OAL_IO_PRINT` silencing;
- Kirin 659 partition/AnyKernel3 behavior;
- SukiSU integration points.

After a merge:

1. Run `./scripts/integrate-sukisu.sh`.
2. Run `./build.sh --fast`.
3. Flash via `fastboot flash kernel` and verify boot/root/SELinux.
4. Only then push to `main` and let the cloud workflow build the release artifacts.

If the upstream is a different kernel version, do not assume the SukiSU patch still applies. Re-check `do_execveat_common` and `sepolicy.c` markers first.

## 3. Version rollback

The previous KernelSU-Next mainline is preserved as the `legacy-kernelsu-next` tag. It is not part of the current tree.

To inspect it without changing `main`:

```bash
git fetch --tags
git switch --detach legacy-kernelsu-next
```

To return to the SukiSU mainline:

```bash
git switch main
```

Do not resurrect the old workflow or `drivers/kernelsu` source into `main`. If a SukiSU update fails, revert the `scripts/sukisu.env` change or pin the previous `SUKISU_REF`; that is the intended rollback path.

## 4. Private mirror

If a private mirror repository is configured, sync it after a verified public release:

```bash
git push private main --tags
```

The private mirror is a copy, not the source of truth. Keep the public repository's `main` and tags authoritative unless the project is intentionally moved.
