#!/data/data/com.termux/files/usr/bin/sh
# ==============================================================================
# NDK installation from lzhiyong/termux-ndk
# Downloads pre-built NDK r29 (aarch64, Zig+musl static)
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
. "${SCRIPT_DIR}/../config.sh"
. "${SCRIPT_DIR}/common.sh"

install_ndk() {
    step "Installing Android NDK ${NDK_VERSION}"

    # Check if already installed
    if [ -d "${NDK_DIR}" ] && [ -f "${NDK_DIR}/toolchains/llvm/prebuilt/linux-x86_64/bin/clang" ]; then
        info "NDK ${NDK_VERSION} already installed at ${NDK_DIR}"
        info "Skipping download. Use --force-ndk to reinstall."
        return 0
    fi

    local archive="${BUILD_DIR}/android-ndk-${NDK_VERSION}-aarch64.7z"

    # Download if not cached
    if [ ! -f "${archive}" ]; then
        mkdir -p "${BUILD_DIR}"
        info "NDK download size: ~348 MB"
        download_file "${NDK_DOWNLOAD_URL}" "${archive}"
    else
        info "Using cached NDK archive"
    fi

    # Extract
    mkdir -p "${INSTALL_BASE}"
    extract_archive "${archive}" "${INSTALL_BASE}"

    # Verify installation
    if [ -d "${NDK_DIR}" ]; then
        success "NDK ${NDK_VERSION} installed to ${NDK_DIR}"
        success "Clang version: $(${NDK_DIR}/toolchains/llvm/prebuilt/linux-x86_64/bin/clang --version 2>&1 | head -n1)"
    else
        # Some archives extract without the top-level directory
        # Check if the files are directly in INSTALL_BASE
        if [ -f "${INSTALL_BASE}/toolchains/llvm/prebuilt/linux-x86_64/bin/clang" ]; then
            mv "${INSTALL_BASE}/toolchains" "${NDK_DIR}-toolchains"
            mkdir -p "${NDK_DIR}"
            mv "${NDK_DIR}-toolchains" "${NDK_DIR}/toolchains"
            # Move other directories if present
            for d in "${INSTALL_BASE}"/sysroot "${INSTALL_BASE}"/meta "${INSTALL_BASE}"/build "${INSTALL_BASE}"/sources; do
                [ -d "$d" ] && mv "$d" "${NDK_DIR}/"
            done
            success "NDK ${NDK_VERSION} installed to ${NDK_DIR}"
        else
            warn "NDK extraction may need manual verification at ${NDK_DIR}"
        fi
    fi

    # Clean up archive to save space
    if [ -f "${archive}" ]; then
        info "Cleaning up NDK archive..."
        rm -f "${archive}"
    fi
}

uninstall_ndk() {
    step "Removing Android NDK"
    if [ -d "${NDK_DIR}" ]; then
        rm -rf "${NDK_DIR}"
        success "NDK removed from ${NDK_DIR}"
    else
        info "NDK not found at ${NDK_DIR}"
    fi
}

ndk_is_installed() {
    [ -d "${NDK_DIR}" ] && [ -f "${NDK_DIR}/toolchains/llvm/prebuilt/linux-x86_64/bin/clang" ]
}
