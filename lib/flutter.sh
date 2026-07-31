#!/data/data/com.termux/files/usr/bin/sh
# ==============================================================================
# Flutter SDK installation: clone, patch, build engine
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
. "${SCRIPT_DIR}/../config.sh"
. "${SCRIPT_DIR}/common.sh"

clone_flutter() {
    step "Cloning Flutter SDK ${FLUTTER_VERSION}"

    if [ -d "${FLUTTER_DIR}" ]; then
        info "Flutter directory exists at ${FLUTTER_DIR}"
        cd "${FLUTTER_DIR}"

        # Check if it's the right version
        local current_tag
        current_tag=$(git describe --tags --abbrev=0 2>/dev/null || echo "unknown")
        if [ "$current_tag" = "${FLUTTER_VERSION}" ]; then
            info "Flutter ${FLUTTER_VERSION} already cloned"
            return 0
        fi

        warn "Existing Flutter is version ${current_tag}, expected ${FLUTTER_VERSION}"
        confirm "Re-clone Flutter ${FLUTTER_VERSION}? (removes current)" || return 0
        cd "${HOME}"
        rm -rf "${FLUTTER_DIR}"
    fi

    git clone "${FLUTTER_REPO}" -b "${FLUTTER_VERSION}" --depth 1 "${FLUTTER_DIR}"
    success "Flutter ${FLUTTER_VERSION} cloned to ${FLUTTER_DIR}"
}

sync_engine_deps() {
    step "Syncing Flutter engine dependencies"

    cd "${FLUTTER_DIR}"

    # Ensure depot_tools is in PATH
    if ! command -v gclient >/dev/null 2>&1; then
        if [ -d "${DEPOT_TOOLS_DIR}" ]; then
            export PATH="${DEPOT_TOOLS_DIR}:${PATH}"
        else
            fatal "depot_tools not found. Run: install_dep_tools"
        fi
    fi

    # Create .gclient file if it doesn't exist
    if [ ! -f "${FLUTTER_DIR}/.gclient" ]; then
        cat > "${FLUTTER_DIR}/.gclient" << 'GCLIENT_EOF'
solutions = [
  {
    "name": "src/flutter",
    "url": "https://github.com/flutter/engine.git",
    "deps_file": "DEPS",
    "managed": False,
    "custom_deps": {
      "src/third_party/dart": None,
      "src/third_party/dart-sdk": None,
      "src/third_party/java_src": None,
      "src/third_party/android_tools": None,
      "src/third_party/go": None,
      "src/third_party/libcxx": None,
      "src/third_party/libcxxabi": None,
      "src/third_party/llvm-build": None,
      "src/third_party/catapult": None,
      "src/third_party/icu": None,
      "src/third_party/harfbuzz": None,
      "src/third_party/freetype": None,
      "src/third_party/swiftshader": None,
      "src/fuchsia": None,
      "src/third_party/dart-sdk": None,
      "src/flutter/third_party/gn": None,
      "src/third_party/brotli": None,
      "src/third_party/abseil-cpp": None,
      "src/third_party/googletest": None,
      "src/third_party/googletest/src/googletest": None,
      "src/third_party/angle": None,
      "src/third_party/swiftshader": None,
      "src/third_party/vulkan-headers": None,
      "src/third_party/vulkan-loader": None,
      "src/third_party/vulkan-tools": None,
      "src/third_party/vulkan-validationlayers": None,
    },
    "custom_vars": {
      "download_emscripten_sdk": False,
      "download_dart_sdk": False,
      "download_android_deps": False,
      "download_linux_deps": False,
      "download_ios_usb": False,
    },
  },
]
GCLIENT_EOF
    fi

    info "Running gclient sync (this may take a while)..."
    info "Tip: This downloads ~5-10GB of engine source code"

    gclient sync -D --no-history --shallow

    success "Engine dependencies synced"
}

apply_patches() {
    step "Applying Termux patches"

    cd "${FLUTTER_DIR}"

    local patches_dir="${SCRIPT_DIR}/../patches"

    # Patch 1: Engine build system
    if [ -f "${patches_dir}/engine.patch" ]; then
        info "Applying engine patch..."
        cd "${FLUTTER_DIR}/engine/src/flutter"
        git apply --check "${patches_dir}/engine.patch" 2>/dev/null && \
            git apply "${patches_dir}/engine.patch" || \
            warn "Engine patch may have conflicts - check manually"
    fi

    # Patch 2: Dart SDK (new)
    if [ -f "${patches_dir}/dart.new.patch" ]; then
        info "Applying Dart SDK patch..."
        cd "${FLUTTER_DIR}/engine/src/flutter/third_party/dart"
        git apply --check "${patches_dir}/dart.new.patch" 2>/dev/null && \
            git apply "${patches_dir}/dart.new.patch" || \
            warn "Dart patch may have conflicts - check manually"
    fi

    # Patch 3: Skia
    if [ -f "${patches_dir}/skia.patch" ]; then
        info "Applying Skia patch..."
        cd "${FLUTTER_DIR}/engine/src/flutter/third_party/skia"
        git apply --check "${patches_dir}/skia.patch" 2>/dev/null && \
            git apply "${patches_dir}/skia.patch" || \
            warn "Skia patch may have conflicts - check manually"
    fi

    # Apply runtime patches from build.py (creates stub headers, fixes SwiftShader, etc.)
    if [ -f "${SCRIPT_DIR}/../build.py" ]; then
        info "Applying runtime patches (setup_termux)..."
        python "${SCRIPT_DIR}/../build.py" setup_termux \
            --root "${FLUTTER_DIR}" \
            --arch arm64 || warn "setup_termux had issues"
    fi

    success "Patches applied"
}

configure_engine() {
    step "Configuring Flutter engine build (${BUILD_MODE})"

    cd "${FLUTTER_DIR}/engine/src/flutter"

    # Create build output directory
    local output_dir="${FLUTTER_DIR}/engine/src/out/linux_${BUILD_MODE}_arm64"
    mkdir -p "${output_dir}"

    # Set up GN args
    local gn_args="is_debug=$([ "$BUILD_MODE" = "debug" ] && echo true || echo false)"
    gn_args="${gn_args} target_os=\"linux\""
    gn_args="${gn_args} target_cpu=\"arm64\""
    gn_args="${gn_args} is_termux=true"
    gn_args="${gn_args} use_system_freetype=true"
    gn_args="${gn_args} use_system_harfbuzz=true"
    gn_args="${gn_args} use_system_expat=true"
    gn_args="${gn_args} use_system_icu=true"
    gn_args="${gn_args} use_system_zlib=true"
    gn_args="${gn_args} use_system_libpng=true"
    gn_args="${gn_args} use_system_libjpeg_turbo=true"
    gn_args="${gn_args} use_custom_sysroot=true"
    gn_args="${gn_args} custom_sysroot=\"${BUILD_DIR}/sysroot\""
    gn_args="${gn_args} termux_api_level=${NDK_API_LEVEL}"
    gn_args="${gn_args} is_termux_host=false"
    gn_args="${gn_args} clang_use_chrome_plugins=false"
    gn_args="${gn_args} use_lld=true"
    gn_args="${gn_args} is_official_build=true"
    gn_args="${gn_args} cc_wrapper=\"ccache\""

    # Find GN tool
    local gn_tool
    if command -v gn >/dev/null 2>&1; then
        gn_tool="gn"
    elif [ -f "${DEPOT_TOOLS_DIR}/gn" ]; then
        gn_tool="${DEPOT_TOOLS_DIR}/gn"
    else
        fatal "GN tool not found. Ensure depot_tools is installed."
    fi

    # Run GN configure
    "${gn_tool}" gen "${output_dir}" --args="${gn_args}"

    success "Engine configured for ${BUILD_MODE} mode"
}

build_engine() {
    step "Building Flutter engine (${BUILD_MODE})"

    cd "${FLUTTER_DIR}/engine/src/flutter"

    local output_dir="${FLUTTER_DIR}/engine/src/out/linux_${BUILD_MODE}_arm64"

    # Find ninja
    local ninja_tool="ninja"
    if [ -f "${SDK_DIR}/ninja" ]; then
        ninja_tool="${SDK_DIR}/ninja"
    fi

    info "Building with ninja -C ${output_dir} flutter"
    info "This will take 1-4 hours depending on your device..."

    "${ninja_tool}" -C "${output_dir}" flutter

    success "Engine build complete!"
}

package_engine() {
    step "Packaging engine artifacts"

    local output_dir="${FLUTTER_DIR}/engine/src/out/linux_${BUILD_MODE}_arm64"
    local cache_dir="${FLUTTER_DIR}/bin/cache"
    local artifacts_dir="${cache_dir}/artifacts/engine/linux-arm64"

    mkdir -p "${artifacts_dir}"

    # Copy engine artifacts
    local artifacts=(
        "flutter_tester"
        "font-subset"
        "icudtl.dat"
        "impellerc"
        "gen_snapshot"
        "libpath_ops.so"
        "libtessellator.so"
    )

    for artifact in "${artifacts[@]}"; do
        if [ -f "${output_dir}/${artifact}" ]; then
            cp "${output_dir}/${artifact}" "${artifacts_dir}/"
            success "  Copied: ${artifact}"
        else
            warn "  Missing: ${artifact}"
        fi
    done

    # Copy gen snapshots
    local gen_dir="${output_dir}/gen"
    if [ -d "${gen_dir}" ]; then
        for snapshot in \
            "flutter/lib/snapshot/isolate_snapshot.bin" \
            "flutter/lib/snapshot/vm_isolate_snapshot.bin" \
            "frontend_server_aot.dart.snapshot" \
            "const_finder.dart.snapshot"; do
            if [ -f "${gen_dir}/${snapshot}" ]; then
                cp "${gen_dir}/${snapshot}" "${artifacts_dir}/"
                success "  Copied: ${snapshot}"
            fi
        done
    fi

    # Copy GTK binaries
    local gtk_dir="${output_dir}"
    for gtk_file in "flutter_linux" "gen_snapshot" "libflutter_linux_gtk.so"; do
        if [ -f "${gtk_dir}/${gtk_file}" ]; then
            cp "${gtk_dir}/${gtk_file}" "${artifacts_dir}/"
            success "  Copied: ${gtk_file}"
        fi
    done

    success "Engine artifacts packaged"
}

install_flutter() {
    step "Installing Flutter SDK"

    clone_flutter
    sync_engine_deps
    apply_patches

    if [ "${SKIP_BUILD}" != "true" ]; then
        configure_engine
        build_engine
        package_engine
    fi

    # Create wrapper script
    create_flutter_wrapper

    success "Flutter SDK installed to ${FLUTTER_DIR}"
}

create_flutter_wrapper() {
    info "Creating flutter wrapper script..."
    cat > "${TERMUX_BIN}/flutter" << 'WRAPPER_EOF'
#!/data/data/com.termux/files/usr/bin/sh
# Flutter wrapper script
export ANDROID_SDK_ROOT="${PREFIX}/opt/android-sdk"
export ANDROID_HOME="${PREFIX}/opt/android-sdk"
export ANDROID_NDK="${PREFIX}/opt/android-ndk-r29"
exec "${PREFIX}/opt/flutter/bin/flutter" "$@"
WRAPPER_EOF
    chmod 755 "${TERMUX_BIN}/flutter"
    success "Wrapper created at ${TERMUX_BIN}/flutter"
}

uninstall_flutter() {
    step "Removing Flutter SDK"
    if [ -d "${FLUTTER_DIR}" ]; then
        rm -rf "${FLUTTER_DIR}"
        success "Flutter removed from ${FLUTTER_DIR}"
    else
        info "Flutter not found at ${FLUTTER_DIR}"
    fi

    # Remove wrapper
    if [ -f "${TERMUX_BIN}/flutter" ]; then
        rm -f "${TERMUX_BIN}/flutter"
    fi
}

flutter_is_installed() {
    [ -d "${FLUTTER_DIR}" ] && [ -f "${FLUTTER_DIR}/bin/flutter" ]
}
