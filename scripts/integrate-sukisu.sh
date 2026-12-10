#!/usr/bin/env bash
# Integrate SukiSU Nova into the Hi6250 kernel tree.
# The script is idempotent: it can be run repeatedly after a version bump.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

# Capture optional environment overrides before sourcing the defaults.
REF_OVERRIDE="${SUKISU_REF:-}"
REPO_OVERRIDE="${SUKISU_REPO:-}"
# shellcheck disable=SC1091
source "$ROOT/scripts/sukisu.env"
if [ -n "$REF_OVERRIDE" ]; then SUKISU_REF="$REF_OVERRIDE"; fi
if [ -n "$REPO_OVERRIDE" ]; then SUKISU_REPO="$REPO_OVERRIDE"; fi

KSU_DIR="$ROOT/KernelSU"
KSU_LINK="$ROOT/drivers/kernelsu"

log() { printf '\033[1;34m[*]\033[0m %s\n' "$*"; }
die() { printf '\033[1;31m[-] ERROR:\033[0m %s\n' "$*" >&2; exit 1; }

command -v git >/dev/null 2>&1 || die "git is required"
command -v python3 >/dev/null 2>&1 || die "python3 is required"

log "SukiSU repo:  $SUKISU_REPO"
log "SukiSU ref:   $SUKISU_REF"

rm -rf "$KSU_DIR"
git init -q "$KSU_DIR"
git -C "$KSU_DIR" remote add origin "$SUKISU_REPO"

# GitHub supports fetching a full commit SHA. Fall back to the builtin branch
# only when a branch/tag fetch is requested or the SHA is not advertised.
if git -C "$KSU_DIR" fetch --depth 1 origin "$SUKISU_REF" 2>/dev/null; then
    git -C "$KSU_DIR" checkout -q FETCH_HEAD
else
    log "Direct ref fetch failed; retrying via builtin-new"
    git -C "$KSU_DIR" fetch --depth 1 origin builtin-new
    git -C "$KSU_DIR" checkout -q "$SUKISU_REF" 2>/dev/null \
        || git -C "$KSU_DIR" checkout -q FETCH_HEAD
fi

test -f "$KSU_DIR/kernel/Kconfig" || die "SukiSU kernel/Kconfig not found"
test -f "$KSU_DIR/kernel/selinux/sepolicy.c" || die "SukiSU selinux/sepolicy.c not found"

log "Linking SukiSU kernel module into drivers/kernelsu"
rm -rf "$KSU_LINK"
ln -s ../KernelSU/kernel "$KSU_LINK"
test -f "$KSU_LINK/Kconfig" || die "drivers/kernelsu symlink is broken"

log "Patching Huawei 4.9 SELinux compatibility"
python3 - <<'PY'
from pathlib import Path

p = Path("KernelSU/kernel/selinux/sepolicy.c")
s = p.read_text()
s = s.replace("db->type_attr_map_array", "db->type_attr_map")
s = s.replace(
    "ebitmap_init(&db->type_attr_map[value - 1]);",
    "ebitmap_init(&db->type_attr_map[value - 1], false);",
)
p.write_text(s)
PY

log "Adding execve hook"
python3 - <<'PY'
from pathlib import Path

p = Path("fs/exec.c")
s = p.read_text()
if "ksu_handle_execveat" not in s:
    marker = "static int do_execveat_common(int fd, struct filename *filename,\n"
    if marker not in s:
        raise SystemExit("do_execveat_common marker not found in fs/exec.c")
    extern = (
        "#ifdef CONFIG_KSU\n"
        "extern int ksu_handle_execveat(int *fd, struct filename **filename_ptr, "
        "void *argv, void *envp, int *flags);\n"
        "#endif\n\n"
    )
    s = s.replace(marker, extern + marker, 1)
    old = "\tif (IS_ERR(filename))\n\t\treturn PTR_ERR(filename);\n"
    new = old + (
        "\n#ifdef CONFIG_KSU\n"
        "\tksu_handle_execveat(&fd, &filename, &argv, &envp, &flags);\n"
        "#endif\n"
    )
    if old not in s:
        raise SystemExit("IS_ERR(filename) marker not found in fs/exec.c")
    s = s.replace(old, new, 1)
    p.write_text(s)
PY

log "Registering drivers/kernelsu in Kconfig and Makefile"
python3 - <<'PY'
from pathlib import Path

kconfig = Path("drivers/Kconfig")
s = kconfig.read_text()
if 'source "drivers/kernelsu/Kconfig"' not in s:
    if "\nendmenu" not in s:
        raise SystemExit("endmenu not found in drivers/Kconfig")
    s = s.replace("\nendmenu", '\nsource "drivers/kernelsu/Kconfig"\nendmenu', 1)
    kconfig.write_text(s)

makefile = Path("drivers/Makefile")
s = makefile.read_text()
if "obj-$(CONFIG_KSU) += kernelsu/" not in s:
    makefile.write_text(s.rstrip("\n") + "\nobj-$(CONFIG_KSU) += kernelsu/\n")
PY

log "Writing SukiSU kernel configuration"
python3 - <<'PY'
from pathlib import Path

p = Path("arch/arm64/configs/phenix_defconfig")
lines = p.read_text().splitlines()
kept = [
    line for line in lines
    if not line.startswith("CONFIG_KSU")
    and not line.startswith("# CONFIG_KSU")
    and line.strip() != "# SusFS 1.5.5"
]
block = [
    "",
    "CONFIG_KSU=y",
    "CONFIG_KSU_LSM_SECURITY_HOOKS=y",
    "CONFIG_KSU_SHELL_HAS_SU_ALWAYS=y",
    "# CONFIG_KSU_SUSFS is not set",
    "# CONFIG_KSU_KPROBES_HOOK is not set",
    "# CONFIG_KSU_MANUAL_HOOK is not set",
]
p.write_text("\n".join(kept + block) + "\n")
PY

log "Verifying integration"
test -L "$KSU_LINK" || die "drivers/kernelsu is not a symlink"
grep -q 'obj-$(CONFIG_KSU) += kernelsu/' drivers/Makefile || die "Makefile entry missing"
grep -q 'source "drivers/kernelsu/Kconfig"' drivers/Kconfig || die "Kconfig entry missing"
grep -q '^CONFIG_KSU=y$' arch/arm64/configs/phenix_defconfig || die "CONFIG_KSU missing"
grep -q '^# CONFIG_KSU_SUSFS is not set$' arch/arm64/configs/phenix_defconfig || die "SUSFS is not disabled"

log "SukiSU integration complete: $SUKISU_DISPLAY"
