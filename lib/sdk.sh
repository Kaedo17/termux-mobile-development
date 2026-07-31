#!/data/data/com.termux/files/usr/bin/sh
# ==============================================================================
# Android SDK installation from lzhiyong/termux-ndk
# Downloads pre-built SDK with cmake, ninja, build-tools, platform-tools
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
. "${SCRIPT_DIR}/../config.sh"
. "${SCRIPT_DIR}/common.sh"

install_sdk() {
    step "Installing Android SDK"

    # Check if already installed
    if [ -d "${SDK_DIR}" ] && [ -d "${SDK_DIR}/platform-tools" ]; then
        info "Android SDK already installed at ${SDK_DIR}"
        info "Skipping download. Use --force-sdk to reinstall."
        return 0
    fi

    local archive="${BUILD_DIR}/android-sdk-aarch64.7z"

    # Download if not cached
    if [ ! -f "${archive}" ]; then
        mkdir -p "${BUILD_DIR}"
        info "SDK download size: ~304 MB"
        download_file "${SDK_DOWNLOAD_URL}" "${archive}"
    else
        info "Using cached SDK archive"
    fi

    # Extract
    mkdir -p "${INSTALL_BASE}"
    extract_archive "${archive}" "${INSTALL_BASE}"

    # The archive may extract as "android-sdk" or directly into the base
    if [ ! -d "${SDK_DIR}" ] && [ -d "${INSTALL_BASE}/platform-tools" ]; then
        # Files extracted directly into INSTALL_BASE
        mkdir -p "${SDK_DIR}"
        for item in "${INSTALL_BASE}/platform-tools" "${INSTALL_BASE}/cmdline-tools" \
                    "${INSTALL_BASE}/build-tools" "${INSTALL_BASE}/cmake" \
                    "${INSTALL_BASE}/ninja" "${INSTALL_BASE}/tools"; do
            [ -d "$item" ] && mv "$item" "${SDK_DIR}/"
        done
    fi

    # Verify installation
    if [ -d "${SDK_DIR}" ]; then
        success "Android SDK installed to ${SDK_DIR}"

        # Verify key components
        if [ -f "${SDK_DIR}/platform-tools/adb" ]; then
            success "ADB available: $(ls -la "${SDK_DIR}/platform-tools/adb" 2>/dev/null | awk '{print $NF}')"
        fi

        if [ -d "${SDK_DIR}/build-tools" ]; then
            success "Build tools: $(ls "${SDK_DIR}/build-tools/" 2>/dev/null)"
        fi

        if [ -d "${SDK_DIR}/cmake" ]; then
            success "CMake: $(ls "${SDK_DIR}/cmake/" 2>/dev/null)"
        fi
    else
        warn "SDK extraction may need manual verification at ${SDK_DIR}"
    fi

    # Clean up archive to save space
    if [ -f "${archive}" ]; then
        info "Cleaning up SDK archive..."
        rm -f "${archive}"
    fi
}

uninstall_sdk() {
    step "Removing Android SDK"
    if [ -d "${SDK_DIR}" ]; then
        rm -rf "${SDK_DIR}"
        success "SDK removed from ${SDK_DIR}"
    else
        info "SDK not found at ${SDK_DIR}"
    fi
}

sdk_is_installed() {
    [ -d "${SDK_DIR}" ] && [ -d "${SDK_DIR}/platform-tools" ]
}
