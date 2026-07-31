# termux-flutter-installer

<p align="center">
  <img src="https://img.shields.io/badge/Flutter-3.44.8-blue?logo=flutter" alt="Flutter 3.44.8">
  <img src="https://img.shields.io/badge/NDK-r29-green?logo=android" alt="NDK r29">
  <img src="https://img.shields.io/badge/Termux-aarch64-purple?logo=terminal" alt="Termux">
  <img src="https://img.shields.io/badge/Platform-Android_9%2B-brightgreen" alt="Android 9+">
</p>

<p align="center">
  <b>All-in-one Flutter SDK + Android SDK + NDK installer for Termux</b><br>
  <i>Build Flutter apps natively on your Android device</i>
</p>

---

## Quick Start

```bash
# Install everything (Flutter + SDK + NDK)
bash install.sh
```

That's it! One command gets you a fully working Flutter development environment on Termux.

---

## What Gets Installed

| Component | Version | Source |
|-----------|---------|--------|
| **Flutter SDK** | 3.44.8 | [flutter/flutter](https://github.com/flutter/flutter) |
| **Android NDK** | r29 (29.0.14206865) | [lzhiyong/termux-ndk](https://github.com/lzhiyong/termux-ndk) |
| **Android SDK** | build-tools 35.0.0 | [lzhiyong/termux-ndk](https://github.com/lzhiyong/termux-ndk) |
| **CMake** | 4.2.1 | Included with SDK |
| **Ninja** | 1.13.2 | Included with SDK |
| **OpenJDK** | 17 | Termux packages |
| **ADB** | platform-tools 35.0.2 | Included with SDK |
| **Clang** | 21.0.0 | NDK toolchain |

## Installation Options

```bash
# Full install (default)
bash install.sh

# Install with engine build (takes 1-4 hours)
bash install.sh --build-engine

# Install release engine (smaller, faster, no debug symbols)
bash install.sh --build-engine --release

# Install only specific components
bash install.sh --ndk-only
bash install.sh --sdk-only
bash install.sh --flutter-only

# Force re-download
bash install.sh --force-ndk --force-sdk --force-flutter

# Skip engine compilation
bash install.sh --skip-build

# Verify installation
bash install.sh --verify-only

# Uninstall everything
bash install.sh --uninstall
```

## Requirements

- **Android 9+** (API 28+)
- **aarch64** architecture (64-bit ARM)
- **~5 GB** free disk space
- **~2 hours** for engine build (optional, skip with `--skip-build`)
- **Termux** from [F-Droid](https://f-droid.org/packages/com.termux/) (not Play Store)

## Project Structure

```
termux-flutter-installer/
├── install.sh                 # Main all-in-one installer
├── config.sh                  # Central configuration (versions, URLs)
├── lib/
│   ├── common.sh             # Utilities, logging, colors
│   ├── deps.sh               # Dependency installation
│   ├── ndk.sh                # NDK download & install
│   ├── sdk.sh                # SDK download & install
│   ├── flutter.sh            # Flutter clone, patch, build
│   ├── env.sh                # Environment variables & PATH
│   └── verify.sh             # Post-install verification
├── patches/
│   ├── engine.patch          # Flutter engine Termux build configs
│   ├── dart.new.patch        # Dart SDK Termux compatibility
│   ├── dart.patch            # Simplified Dart patch
│   └── skia.patch            # Skia Termux compatibility
├── packages/
│   ├── flutter/
│   │   ├── debian/control    # .deb metadata
│   │   ├── debian/postinst   # Post-install script
│   │   ├── debian/preinst    # Pre-install checks
│   │   └── build-deb.sh     # Build Flutter .deb
│   ├── ndk/
│   │   ├── debian/control
│   │   ├── debian/postinst
│   │   ├── debian/preinst
│   │   └── build-deb.sh     # Build NDK .deb
│   └── sdk/
│       ├── debian/control
│       ├── debian/postinst
│       ├── debian/preinst
│       └── build-deb.sh     # Build SDK .deb
├── build.py                   # Python build orchestrator
├── build.toml                 # Build configuration
├── package.yaml               # Package definition
├── package.py                 # .deb packaging logic
├── sysroot.py                 # Termux sysroot builder
├── utils.py                   # Python utilities
├── .gclient                   # GClient config for engine deps
├── requirements.txt           # Python dependencies
└── README.md                  # This file
```

## Building .deb Packages

You can also generate standalone `.deb` files:

```bash
# Build all packages
bash packages/flutter/build-deb.sh
bash packages/ndk/build-deb.sh
bash packages/sdk/build-deb.sh

# Install a .deb
dpkg -i dist/termux-flutter_3.44.8_aarch64.deb
apt install -f
```

## Environment Variables

After installation, these are automatically configured:

```bash
export ANDROID_SDK_ROOT="${PREFIX}/opt/android-sdk"
export ANDROID_HOME="${PREFIX}/opt/android-sdk"
export ANDROID_NDK="${PREFIX}/opt/android-ndk-r29"
export JAVA_HOME="${PREFIX}/opt/openjdk"
export FLUTTER_ROOT="${PREFIX}/opt/flutter"
export PATH="${FLUTTER_ROOT}/bin:${PATH}"
export PATH="${ANDROID_SDK_ROOT}/cmdline-tools/latest/bin:${PATH}"
export PATH="${ANDROID_SDK_ROOT}/platform-tools:${PATH}"
export PATH="${ANDROID_NDK}/toolchains/llvm/prebuilt/linux-x86_64/bin:${PATH}"
```

To apply them:
```bash
source ${PREFIX}/etc/profile.d/flutter-dev.sh
```

## Running Flutter Apps

### Option 1: Linux Desktop (via Termux:X11)

```bash
# Install Termux:X11
pkg install x11-repo
pkg install termux-x11-nightly

# Launch Termux:X11
termux-x11 :0 &
export DISPLAY=:0

# Create and run a Flutter app
flutter create my_app
cd my_app
flutter run -d linux
```

### Option 2: Android Device (via ADB)

```bash
# Connect device via USB and enable USB debugging
flutter devices
flutter run -d <device_id>
```

### Option 3: Web Server

```bash
flutter run -d web-server --web-port 8080
# Open http://localhost:8080 on your device
```

## Building from Source (Engine)

Building the Flutter engine from source takes 1-4 hours on a typical Android device.

```bash
# Install depot_tools
git clone https://chromium.googlesource.com/chromium/tools/depot_tools.git ~/.termux-flutter-build/depot_tools
export PATH="$HOME/.termux-flutter-build/depot_tools:$PATH"

# Clone Flutter
git clone https://github.com/flutter/flutter -b 3.44.8 ~/opt/flutter
cd ~/opt/flutter

# Sync engine deps
gclient sync -D --no-history

# Apply patches
cd engine/src/flutter
git apply ~/termux-flutter-installer/patches/engine.patch
cd third_party/dart
git apply ~/termux-flutter-installer/patches/dart.new.patch
cd ../../skia
git apply ~/termux-flutter-installer/patches/skia.patch

# Configure with GN
cd ~/opt/flutter/engine/src/out
mkdir -p linux_debug_arm64
gn gen linux_debug_arm64 --args='is_debug=true target_os="linux" target_cpu="arm64" is_termux=true'

# Build (1-4 hours)
ninja -C linux_debug_arm64 flutter
```

Or use the Python build system:
```bash
pip install -r requirements.txt
python build.py clone
python build.py sync
python build.py setup_termux
python build.py configure
python build.py build
python build.py debuild
```

## Troubleshooting

### "Flutter doctor" shows errors
```bash
flutter doctor -v
# Check that all paths are set correctly
echo $ANDROID_SDK_ROOT
echo $ANDROID_NDK
```

### Engine build fails
```bash
# Check available disk space (need 5+ GB)
df -h ~

# Check available memory
free -m

# Try debug mode (smaller, faster to build)
bash install.sh --build-engine --debug
```

### "Command not found: flutter"
```bash
# Source the environment
source ${PREFIX}/etc/profile.d/flutter-dev.sh

# Or restart your shell
exec bash
```

### gclient sync fails
```bash
# Ensure depot_tools is in PATH
export PATH="$HOME/.termux-flutter-build/depot_tools:$PATH"

# Retry with verbose output
gclient sync -D --no-history --verbose
```

### NDK extraction fails
```bash
# Install p7zip
pkg install p7zip

# Extract manually
7z x android-ndk-r29-aarch64.7z -o${PREFIX}/opt/
```

### Android 14+ compatibility
> **Note:** This build may not work perfectly on Android 14+. Some users report issues with the Termux:X11 display server. Consider using Android 13 or below for the best experience.

## Credits

This project builds on the work of:

- **[SevenDreamer/termux-flutter](https://github.com/SevenDreamer/termux-flutter)** — Flutter engine build system for Termux
- **[lzhiyong/termux-ndk](https://github.com/lzhiyong/termux-ndk)** — Android NDK and SDK for Termux
- **[mumumusuc/termux-flutter](https://github.com/mumumusuc/termux-flutter)** — Original Flutter for Termux project
- **[Sohil876/termux-sdk-installer](https://github.com/Sohil876/termux-sdk-installer)** — Android SDK installer for Termux

## License

This project is licensed under the GPL-3.0 License. See [LICENSE](LICENSE) for details.

Flutter is a trademark of Google LLC. Android is a trademark of Google LLC.
