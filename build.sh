#!/usr/bin/env bash
# ==============================================================================
# HiSilicon Kirin 659 (Hi6250) Linux 4.9 KernelSU Automated Builder
# Architected & Engineered by Q.S@RDOR & Antigravity
# ==============================================================================
set -euo pipefail

# ANSI Color Palette
BOLD='\033[1m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

log_info()    { echo -e "${BLUE}[*]${NC} $*"; }
log_success() { echo -e "${GREEN}[+]${NC} ${BOLD}$*${NC}"; }
log_warn()    { echo -e "${YELLOW}[!]${NC} $*"; }
log_error()   { echo -e "${RED}[-] ERROR:${NC} $*" >&2; }

# Paths and Config
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR"

TOOLCHAIN_DIR="${SCRIPT_DIR}/toolchain"
TOOLCHAIN_NAME="gcc-arm-8.3-2019.03-x86_64-aarch64-linux-gnu"
TOOLCHAIN_TAR="${TOOLCHAIN_NAME}.tar.xz"
TOOLCHAIN_URL="https://developer.arm.com/-/media/Files/downloads/gnu-a/8.3-2019.03/binrel/${TOOLCHAIN_TAR}"
OUT_DIR="${SCRIPT_DIR}/out"
OUT_IMAGES_DIR="${SCRIPT_DIR}/out_images"
DEFCONFIG_FILE="arch/arm64/configs/phenix_defconfig"
KSU_APK_URL="https://github.com/KernelSU-Next/KernelSU-Next/releases/download/v3.4.2/KernelSU_Next_v3.4.2_33355-release.apk"

# Kirin 659 Memory Offsets & Base Addresses
KIRIN_OFFSETS="--base 0x00478000 --kernel_offset 0x00008000 --ramdisk_offset 0x0ff88000 --second_offset 0x00e88000 --tags_offset 0x07988000 --header_version 0"
CMDLINE_COMMON="loglevel=4 coherent_pool=512K page_tracker=on slub_min_objects=12 unmovable_isolate1=2:192M,3:224M,4:256M printktimer=0xfff0a000,0x534,0x538 buildvariant=user"

FAST_MODE=0
CLEAN_BUILD=0
FORCE_DEFCONFIG=0

usage() {
    cat <<EOF
Usage: ./build.sh [OPTIONS]

Options:
  -f, --fast       Fast local test build: incremental compile + permissive .img only
                   (skips enforcing image, APK download, AnyKernel3 & release ZIP)
  -c, --clean      Clean out/ directory before building
  -d, --defconfig  Force regenerate out/.config from phenix_defconfig
  -h, --help       Show this help message

Examples:
  ./build.sh --fast    # Rapid local edit -> build -> fastboot flash kernel loop
  ./build.sh           # Full release build matching GitHub Actions CI
EOF
}

parse_args() {
    while [ "$#" -gt 0 ]; do
        case "$1" in
            -f|--fast)      FAST_MODE=1 ;;
            -c|--clean)     CLEAN_BUILD=1 ;;
            -d|--defconfig) FORCE_DEFCONFIG=1 ;;
            -h|--help)      usage; exit 0 ;;
            *)
                log_error "Unknown option: $1"
                usage
                exit 1
                ;;
        esac
        shift
    done
}

acquire_toolchain() {
    if [ ! -d "${TOOLCHAIN_DIR}/${TOOLCHAIN_NAME}" ]; then
        log_info "ARM GCC 8.3 toolchain not found. Downloading..."
        mkdir -p "${TOOLCHAIN_DIR}"
        wget -c --show-progress -q "${TOOLCHAIN_URL}" -O "${TOOLCHAIN_DIR}/${TOOLCHAIN_TAR}"
        log_info "Extracting toolchain..."
        tar -xf "${TOOLCHAIN_DIR}/${TOOLCHAIN_TAR}" -C "${TOOLCHAIN_DIR}"
        rm -f "${TOOLCHAIN_DIR}/${TOOLCHAIN_TAR}"
    fi
    export PATH="${TOOLCHAIN_DIR}/${TOOLCHAIN_NAME}/bin:${PATH}"
    log_success "Compiler: $(aarch64-linux-gnu-gcc --version | head -n 1)"
}

compile_kernel() {
    export ARCH=arm64
    export SUBARCH=arm64
    export CROSS_COMPILE=aarch64-linux-gnu-

    local cores cc_cmd
    cores=$(nproc --all 2>/dev/null || nproc 2>/dev/null || echo 4)

    if command -v ccache >/dev/null 2>&1; then
        export CCACHE_DIR="${CCACHE_DIR:-${HOME}/.cache/ccache}"
        cc_cmd="ccache aarch64-linux-gnu-gcc"
        log_info "ccache enabled (${CCACHE_DIR})"
    else
        cc_cmd="aarch64-linux-gnu-gcc"
    fi

    if [ "${CLEAN_BUILD}" -eq 1 ]; then
        log_info "Cleaning ${OUT_DIR}..."
        rm -rf "${OUT_DIR}"
    fi

    if [ "${FORCE_DEFCONFIG}" -eq 1 ] || [ ! -f "${OUT_DIR}/.config" ] || [ "${DEFCONFIG_FILE}" -nt "${OUT_DIR}/.config" ]; then
        log_info "Generating kernel configuration via phenix_defconfig..."
        make O=out phenix_defconfig
    else
        log_info "Reusing existing out/.config (pass --defconfig to force regenerate)"
    fi

    log_info "Compiling Linux 4.9 kernel using ${cores} threads..."
    make O=out CC="${cc_cmd}" KCFLAGS="-w" -j"${cores}"

    if [ ! -f "out/arch/arm64/boot/Image.gz" ]; then
        log_error "Kernel binary Image.gz was not produced. Compilation failed."
        exit 1
    fi
    log_success "Kernel binary compiled: out/arch/arm64/boot/Image.gz"
}

assemble_images() {
    mkdir -p "${OUT_IMAGES_DIR}"
    local date_tag
    date_tag=$(date +%d%m%y)

    log_info "Packing Permissive boot image (Recommended for Treble GSIs)..."
    python3 tools/mkbootimg --kernel out/arch/arm64/boot/Image.gz \
        ${KIRIN_OFFSETS} \
        --cmdline "${CMDLINE_COMMON} androidboot.selinux=permissive" \
        --output "${OUT_IMAGES_DIR}/Phenix_KSU-permissive-${date_tag}.img"

    if [ "${FAST_MODE}" -eq 0 ]; then
        log_info "Packing Enforcing boot image..."
        python3 tools/mkbootimg --kernel out/arch/arm64/boot/Image.gz \
            ${KIRIN_OFFSETS} \
            --cmdline "${CMDLINE_COMMON} androidboot.selinux=enforcing" \
            --output "${OUT_IMAGES_DIR}/Phenix_KSU-enforcing-${date_tag}.img"
    fi

    log_success "Flashable image(s) saved to: ${OUT_IMAGES_DIR}/"
    ls -lh "${OUT_IMAGES_DIR}"/Phenix_KSU-*-${date_tag}.img
}

package_release() {
    local date_tag
    date_tag=$(date +%d%m%y)

    if [ ! -f "${OUT_IMAGES_DIR}/KernelSU_Next_v3.4.2_33355.apk" ]; then
        log_info "Fetching matching KernelSU-Next v3.4.2 Manager APK..."
        curl -sSL "${KSU_APK_URL}" -o "${OUT_IMAGES_DIR}/KernelSU_Next_v3.4.2_33355.apk"
    else
        log_info "Using cached KernelSU_Next_v3.4.2_33355.apk"
    fi

    log_info "Packaging AnyKernel3 flashable zip for recovery/manager..."
    local ak3_dir="${OUT_DIR}/anykernel3"
    if [ ! -d "${ak3_dir}/META-INF" ]; then
        rm -rf "${ak3_dir}"
        git clone --depth 1 -q https://github.com/osm0sis/AnyKernel3.git "${ak3_dir}"
        rm -rf "${ak3_dir}/.git" "${ak3_dir}/README.md"
    fi
    cp tools/anykernel3/anykernel.sh "${ak3_dir}/anykernel.sh"
    cp out/arch/arm64/boot/Image.gz "${ak3_dir}/Image.gz"
    cd "${ak3_dir}"
    zip -9 -q -r "${OUT_IMAGES_DIR}/Phenix_KSU-v3.4.2-${date_tag}-AnyKernel3.zip" * -x "*.git*" "README.md" "*placeholder"
    cd "${SCRIPT_DIR}"

    log_info "Integrating flasher scripts..."
    cp tools/flasher/flash.bat tools/flasher/flash.sh "${OUT_IMAGES_DIR}/"

    cd "${OUT_IMAGES_DIR}"
    sha256sum Phenix_KSU-*-${date_tag}.img KernelSU_Next_*.apk flash.* Phenix_KSU-v3.4.2-${date_tag}-AnyKernel3.zip > SHA256SUMS.txt
    zip -9 -q "Phenix_KSU-v3.4.2-${date_tag}.zip" Phenix_KSU-*-${date_tag}.img KernelSU_Next_v3.4.2_33355.apk flash.bat flash.sh Phenix_KSU-v3.4.2-${date_tag}-AnyKernel3.zip SHA256SUMS.txt
    cd "${SCRIPT_DIR}"

    log_success "Standalone Release ZIP ready: ${OUT_IMAGES_DIR}/Phenix_KSU-v3.4.2-${date_tag}.zip"
    log_success "AnyKernel3 ZIP ready: ${OUT_IMAGES_DIR}/Phenix_KSU-v3.4.2-${date_tag}-AnyKernel3.zip"
}

main() {
    parse_args "$@"

    echo -e "${BOLD}${BLUE}================================================================${NC}"
    if [ "${FAST_MODE}" -eq 1 ]; then
        echo -e "${BOLD}${BLUE} HiSilicon Kirin 659 (Hi6250) Fast Local Test Builder           ${NC}"
    else
        echo -e "${BOLD}${BLUE} HiSilicon Kirin 659 (Hi6250) KernelSU Automated Builder        ${NC}"
    fi
    echo -e "${BOLD}${BLUE}================================================================${NC}"

    acquire_toolchain
    compile_kernel
    assemble_images
    if [ "${FAST_MODE}" -eq 0 ]; then
        package_release
    else
        log_info "Fast mode: skipped enforcing image, APK, AnyKernel3 & release ZIP."
    fi

    echo -e "${GREEN}================================================================${NC}"
    echo -e "${GREEN}[+] Build completed successfully!                               ${NC}"
    echo -e "${GREEN}================================================================${NC}"
}

main "$@"
