#!/data/data/com.termux/files/usr/bin/sh
# ==============================================================================
# Dependencies installation: system packages, Java, build tools
# ==============================================================================

# Source common utilities and config
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
. "${SCRIPT_DIR}/../config.sh"
. "${SCRIPT_DIR}/common.sh"

# --- System dependencies ---
SYSTEM_PACKAGES=(
    git
    curl
    wget
    python
    jq
    tar
    xz-utils
    p7zip
    which
    clang
    cmake
    ninja
    pkg-config
    gtk3
    xorgproto
    libx11
    libxcomposite
    libxdamage
    libxinerama
    libxkbcommon
    libxrandr
    libxrender
    libxi
    libxtst
    libxcursor
    libxft
    fontconfig
    freetype
    harfbuzz
    libcairo
    libpango
    libgdk-pixbuf
    libglib
    libepoxy
    libgraphite
    libjpeg-turbo
    libpng
    libtiff
    libexpat
    libffi
    liblzma
    libpixman
    zlib
    zstd
    brotli
    dbus
    fribidi
    pcre2
    libglvnd
    wayland
    libwayland
    libxau
    libxcb
    libxdmcp
    libxext
    libxfixes
    at-spi2-core
    swiftshader
    libbz2
    libzip
    unzip
)

# --- Core build dependencies (minimum required) ---
CORE_PACKAGES=(
    git
    curl
    wget
    python
    jq
    tar
    xz-utils
    p7zip
    which
    clang
    cmake
    ninja
    pkg-config
)

install_core_deps() {
    step "Installing core build dependencies"
    pkg_install "${CORE_PACKAGES[@]}"
    success "Core dependencies installed"
}

install_full_deps() {
    step "Installing all build dependencies"

    pkg_update
    pkg_install "${SYSTEM_PACKAGES[@]}"

    success "All dependencies installed"
}

install_java() {
    step "Installing OpenJDK ${JAVA_VERSION}"
    pkg_install "${JAVA_PKG}"

    # Verify Java installation
    if java -version 2>&1 | grep -q "openjdk"; then
        success "OpenJDK ${JAVA_VERSION} installed: $(java -version 2>&1 | head -n1)"
    else
        warn "Java may not have installed correctly. Check: java -version"
    fi
}

install_dep_tools() {
    step "Installing Google depot_tools"

    if [ -d "${DEPOT_TOOLS_DIR}" ]; then
        info "depot_tools already exists at ${DEPOT_TOOLS_DIR}"
        cd "${DEPOT_TOOLS_DIR}" && git pull --ff-only
    else
        git clone "${DEPOT_TOOLS_URL}" "${DEPOT_TOOLS_DIR}"
    fi

    # Add to PATH for this session
    export PATH="${DEPOT_TOOLS_DIR}:${PATH}"

    # Verify
    if command -v gclient >/dev/null 2>&1; then
        success "depot_tools installed and gclient available"
    else
        warn "gclient not found. May need to restart shell or source PATH."
    fi
}

install_all_deps() {
    install_full_deps
    install_java
    install_dep_tools
}
