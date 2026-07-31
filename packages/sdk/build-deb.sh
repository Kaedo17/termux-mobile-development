#!/data/data/com.termux/files/usr/bin/sh
# ==============================================================================
# Build .deb package for Android SDK
# Usage: ./build-deb.sh [--output DIR]
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/../.." && pwd)"

VERSION="35.0.0"
OUTPUT="${2:-${PROJECT_DIR}/dist}"
ARCH="aarch64"
PKG_NAME="termux-sdk"
DEB_NAME="${PKG_NAME}_${VERSION}_${ARCH}.deb"

echo "Building ${DEB_NAME}..."

# Clean previous build
BUILD_DIR=$(mktemp -d)
trap "rm -rf ${BUILD_DIR}" EXIT

# Create package structure
PKG_DIR="${BUILD_DIR}/${PKG_NAME}_${VERSION}_${ARCH}"
mkdir -p "${PKG_DIR}/data/data/com.termux/files/usr/opt/android-sdk"
mkdir -p "${PKG_DIR}/data/data/com.termux/files/usr/etc/profile.d"
mkdir -p "${PKG_DIR}/DEBIAN"

# Copy control file
cp "${SCRIPT_DIR}/debian/control" "${PKG_DIR}/DEBIAN/control"

# Copy postinst script
cp "${SCRIPT_DIR}/debian/postinst" "${PKG_DIR}/DEBIAN/postinst"
chmod 755 "${PKG_DIR}/DEBIAN/postinst"

# Copy SDK (if downloaded)
SDK_ARCHIVE="${PROJECT_DIR}/dist/android-sdk-aarch64.7z"
if [ -f "${SDK_ARCHIVE}" ]; then
    echo "Extracting SDK..."
    7z x "${SDK_ARCHIVE}" -o"${PKG_DIR}/data/data/com.termux/files/usr/opt/" -y
else
    echo "SDK archive not found. Creating placeholder..."
    cat > "${PKG_DIR}/data/data/com.termux/files/usr/opt/android-sdk/README.md" << 'EOF'
# Android SDK for Termux
Download from: https://github.com/lzhiyong/termux-ndk/releases/tag/android-sdk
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
