#!/data/data/com.termux/files/usr/bin/sh
# ==============================================================================
# termux-flutter-installer: Central Configuration
# All version numbers, URLs, and paths in one place.
# ==============================================================================

# --- Flutter ---
FLUTTER_VERSION="3.44.8"
FLUTTER_REPO="https://github.com/flutter/flutter"
FLUTTER_RELEASE_URL="${FLUTTER_REPO}/archive/refs/tags/${FLUTTER_VERSION}.tar.gz"

# --- Android NDK (from lzhiyong/termux-ndk) ---
NDK_VERSION="r29"
NDK_VERSION_FULL="29.0.14206865"
NDK_CLANG_VERSION="21.0.0"
NDK_API_LEVEL="26"
NDK_RELEASE_TAG="android-ndk"
NDK_DOWNLOAD_URL="https://github.com/lzhiyong/termux-ndk/releases/download/${NDK_RELEASE_TAG}/android-ndk-${NDK_VERSION}-aarch64.7z"

# --- Android SDK (from lzhiyong/termux-ndk) ---
SDK_RELEASE_TAG="android-sdk"
SDK_DOWNLOAD_URL="https://github.com/lzhiyong/termux-ndk/releases/download/${SDK_RELEASE_TAG}/android-sdk-aarch64.7z"
SDK_CMAKE_VERSION="4.2.1"
SDK_NINJA_VERSION="1.13.2"
SDK_BUILD_TOOLS_VERSION="35.0.0"
SDK_PLATFORM_TOOLS_VERSION="35.0.2"

# --- Java ---
JAVA_VERSION="17"
JAVA_PKG="openjdk-${JAVA_VERSION}"

# --- Installation Paths ---
# These are all relative to the Termux prefix (/data/data/com.termux/files/usr)
INSTALL_BASE="${PREFIX}/opt"
FLUTTER_DIR="${INSTALL_BASE}/flutter"
NDK_DIR="${INSTALL_BASE}/android-ndk-${NDK_VERSION}"
SDK_DIR="${INSTALL_BASE}/android-sdk"
JAVA_DIR="${PREFIX}/opt/openjdk"
BUILD_DIR="${HOME}/.termux-flutter-build"

# --- Termux Prefix ---
TERMUX_PREFIX="${PREFIX}"
TERMUX_HOME="${HOME}"
TERMUX_USR="${PREFIX}"
TERMUX_LIB="${PREFIX}/lib"
TERMUX_BIN="${PREFIX}/bin"
TERMUX_ETC="${PREFIX}/etc"
TERMUX_OPT="${PREFIX}/opt"

# --- Build Settings ---
DEFAULT_BUILD_MODE="debug"   # debug, release, or profile
SUPPORTED_ARCHS="aarch64"
MIN_ANDROID_API="24"

# --- depot_tools (for gclient sync) ---
DEPOT_TOOLS_URL="https://chromium.googlesource.com/chromium/tools/depot_tools.git"
DEPOT_TOOLS_DIR="${BUILD_DIR}/depot_tools"

# --- Flutter Engine GN Args ---
ENGINE_GN_ARGS="is_termux=true use_system_freetype=true use_system_harfbuzz=true use_system_expat=true use_system_icu=true use_system_zlib=true use_system_libpng=true use_system_libjpeg_turbo=true use_custom_sysroot=true custom_sysroot=\"${BUILD_DIR}/sysroot\" termux_api_level=${NDK_API_LEVEL} is_termux_host=false"
