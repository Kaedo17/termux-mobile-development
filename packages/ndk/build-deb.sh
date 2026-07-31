#!/data/data/com.termux/files/usr/bin/sh
# ==============================================================================
# Build .deb package for Android NDK r29
# Usage: ./build-deb.sh [--output DIR]
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/../.." && pwd)"

VERSION="29.0.14206865"
OUTPUT="${2:-${PROJECT_DIR}/dist}"
ARCH="aarch64"
PKG_NAME="termux-ndk"
DEB_NAME="${PKG_NAME}_${VERSION}_${ARCH}.deb"

echo "Building ${DEB_NAME}..."

# Clean previous build
BUILD_DIR=$(mktemp -d)
trap "rm -rf ${BUILD_DIR}" EXIT

# Create package structure
PKG_DIR="${BUILD_DIR}/${PKG_NAME}_${VERSION}_${ARCH}"
mkdir -p "${PKG_DIR}/data/data/com.termux/files/usr/opt/android-ndk-r29"
mkdir -p "${PKG_DIR}/data/data/com.termux/files/usr/etc/profile.d"
mkdir -p "${PKG_DIR}/DEBIAN"

# Copy control file
cp "${SCRIPT_DIR}/debian/control" "${PKG_DIR}/DEBIAN/control"

# Copy postinst script
cp "${SCRIPT_DIR}/debian/postinst" "${PKG_DIR}/DEBIAN/postinst"
chmod 755 "${PKG_DIR}/DEBIAN/postinst"

# Copy NDK (if downloaded)
NDK_ARCHIVE="${PROJECT_DIR}/dist/android-ndk-r29-aarch64.7z"
if [ -f "${NDK_ARCHIVE}" ]; then
    echo "Extracting NDK..."
    7z x "${NDK_ARCHIVE}" -o"${PKG_DIR}/data/data/com.termux/files/usr/opt/" -y
else
    echo "NDK archive not found. Creating placeholder..."
    cat > "${PKG_DIR}/data/data/com.termux/files/usr/opt/android-ndk-r29/README.md" << 'EOF'
# Android NDK r29 for Termux
Download from: https://github.com/lzhiyong/termux-ndk/releases/tag/android-ndk
EOF
fi

# Calculate installed size
INSTALLED_SIZE=$(du -sk "${PKG_DIR}/data" | cut -f1)
echo "Installed-Size: ${INSTALLED_SIZE}" >> "${PKG_DIR}/DEBIAN/control"

# Build the .deb
mkdir -p "${OUTPUT}"
dpkg-deb --build --root-owner-group "${PKG_DIR}" "${OUTPUT}/${DEB_NAME}"

echo ""
echo "Package created: ${OUTPUT}/${DEB_NAME}"
echo "Size: $(du -h "${OUTPUT}/${DEB_NAME}" | cut -f1)"
echo ""
echo "To install:"
echo "  dpkg -i ${OUTPUT}/${DEB_NAME}"
echo "  apt install -f"
