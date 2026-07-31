#!/data/data/com.termux/files/usr/bin/sh
# ==============================================================================
# Build .deb package for Flutter SDK
# Usage: ./build-deb.sh [--version VERSION] [--output DIR]
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(cd "${SCRIPT_DIR}/../.." && pwd)"

VERSION="${1:-3.44.8}"
OUTPUT="${2:-${PROJECT_DIR}/dist}"
ARCH="aarch64"
PKG_NAME="termux-flutter"
DEB_NAME="${PKG_NAME}_${VERSION}_${ARCH}.deb"

echo "Building ${DEB_NAME}..."

# Clean previous build
BUILD_DIR=$(mktemp -d)
trap "rm -rf ${BUILD_DIR}" EXIT

# Create package structure
PKG_DIR="${BUILD_DIR}/${PKG_NAME}_${VERSION}_${ARCH}"
mkdir -p "${PKG_DIR}/data/data/com.termux/files/usr/opt/flutter"
mkdir -p "${PKG_DIR}/data/data/com.termux/files/usr/bin"
mkdir -p "${PKG_DIR}/data/data/com.termux/files/usr/etc/profile.d"
mkdir -p "${PKG_DIR}/DEBIAN"

# Copy control file
sed "s/Version: .*/Version: ${VERSION}/" "${SCRIPT_DIR}/debian/control" \
    > "${PKG_DIR}/DEBIAN/control"
echo "Architecture: ${ARCH}" >> "${PKG_DIR}/DEBIAN/control"

# Copy postinst script
cp "${SCRIPT_DIR}/debian/postinst" "${PKG_DIR}/DEBIAN/postinst"
chmod 755 "${PKG_DIR}/DEBIAN/postinst"

# Copy Flutter SDK (if it exists locally)
FLUTTER_DIR="${PROJECT_DIR}/flutter"
if [ -d "${FLUTTER_DIR}" ]; then
    echo "Copying Flutter SDK..."
    cp -r "${FLUTTER_DIR}/"* "${PKG_DIR}/data/data/com.termux/files/usr/opt/flutter/"
    # Remove .git to reduce package size
    rm -rf "${PKG_DIR}/data/data/com.termux/files/usr/opt/flutter/.git"
else
    echo "Warning: Flutter directory not found at ${FLUTTER_DIR}"
    echo "Creating placeholder..."
    cat > "${PKG_DIR}/data/data/com.termux/files/usr/opt/flutter/README.md" << 'EOF'
# Flutter SDK for Termux
This is a placeholder. Run the full installer to get the actual SDK.
See: https://github.com/termux-flutter-installer
EOF
fi

# Create wrapper script
cat > "${PKG_DIR}/data/data/com.termux/files/usr/bin/flutter" << 'WRAPPER'
#!/data/data/com.termux/files/usr/bin/sh
export ANDROID_SDK_ROOT="${PREFIX}/opt/android-sdk"
export ANDROID_HOME="${PREFIX}/opt/android-sdk"
export ANDROID_NDK="${PREFIX}/opt/android-ndk-r29"
exec "${PREFIX}/opt/flutter/bin/flutter" "$@"
WRAPPER
chmod 755 "${PKG_DIR}/data/data/com.termux/files/usr/bin/flutter"

# Calculate installed size
INSTALLED_SIZE=$(du -sk "${PKG_DIR}/data" | cut -f1)
sed -i "s/^Installed-Size:.*/Installed-Size: ${INSTALLED_SIZE}/" "${PKG_DIR}/DEBIAN/control" || true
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
