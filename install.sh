#!/data/data/com.termux/files/usr/bin/sh
# ==============================================================================
# termux-flutter-installer
# All-in-one Flutter SDK + Android SDK + NDK installer for Termux
#
# Usage: bash install.sh [OPTIONS]
#
# Options:
#   --all           Install everything (default)
#   --ndk-only      Install only NDK
#   --sdk-only      Install only Android SDK
#   --flutter-only  Install only Flutter (requires NDK + SDK)
#   --build-engine  Build Flutter engine from source (slow, 1-4 hours)
#   --debug         Build engine in debug mode (default)
#   --release       Build engine in release mode
#   --profile       Build engine in profile mode
#   --force-ndk     Force re-download NDK
#   --force-sdk     Force re-download SDK
#   --force-flutter Force re-clone Flutter
#   --skip-build    Clone Flutter but skip engine compilation
#   --skip-patches  Skip applying Termux patches
#   --skip-env      Skip environment variable setup
#   --verify-only   Only run verification
#   --uninstall     Remove all installed components
#   -y, --yes       Skip confirmation prompts
#   -v, --verbose   Verbose output
#   -h, --help      Show this help message
#
# Examples:
#   bash install.sh                     # Install everything
#   bash install.sh --build-engine      # Install + build engine from source
#   bash install.sh --release           # Install + build release engine
#   bash install.sh --ndk-only          # Just install the NDK
#   bash install.sh --verify-only       # Check what's installed
#   bash install.sh --uninstall         # Remove everything
#
# ==============================================================================

set -euo pipefail

# --- Script directory ---
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# --- Source libraries ---
. "${SCRIPT_DIR}/config.sh"
. "${SCRIPT_DIR}/lib/common.sh"
. "${SCRIPT_DIR}/lib/deps.sh"
. "${SCRIPT_DIR}/lib/ndk.sh"
. "${SCRIPT_DIR}/lib/sdk.sh"
. "${SCRIPT_DIR}/lib/flutter.sh"
. "${SCRIPT_DIR}/lib/env.sh"
. "${SCRIPT_DIR}/lib/verify.sh"

# --- Default flags ---
INSTALL_MODE="all"
BUILD_MODE="${DEFAULT_BUILD_MODE}"
SKIP_BUILD="false"
SKIP_PATCHES="false"
SKIP_ENV="false"
FORCE_NDK="false"
FORCE_SDK="false"
FORCE_FLUTTER="false"
AUTO_YES="false"
VERBOSE="false"
VERIFY_ONLY="false"
UNINSTALL="false"

# --- Parse arguments ---
parse_args() {
    while [ $# -gt 0 ]; do
        case "$1" in
            --all)           INSTALL_MODE="all" ;;
            --ndk-only)      INSTALL_MODE="ndk" ;;
            --sdk-only)      INSTALL_MODE="sdk" ;;
            --flutter-only)  INSTALL_MODE="flutter" ;;
            --build-engine)  SKIP_BUILD="false" ;;
            --skip-build)    SKIP_BUILD="true" ;;
            --skip-patches)  SKIP_PATCHES="true" ;;
            --skip-env)      SKIP_ENV="true" ;;
            --debug)         BUILD_MODE="debug" ;;
            --release)       BUILD_MODE="release" ;;
            --profile)       BUILD_MODE="profile" ;;
            --force-ndk)     FORCE_NDK="true" ;;
            --force-sdk)     FORCE_SDK="true" ;;
            --force-flutter) FORCE_FLUTTER="true" ;;
            -y|--yes)        AUTO_YES="true" ;;
            -v|--verbose)    VERBOSE="true" ;;
            --verify-only)   VERIFY_ONLY="true" ;;
            --uninstall)     UNINSTALL="true" ;;
            -h|--help)       show_help; exit 0 ;;
            *)
                error "Unknown option: $1"
                echo "Run with --help for usage information."
                exit 1
                ;;
        esac
        shift
    done
}

show_help() {
    echo ""
    echo "    ============================================================"
    echo "           termux-flutter-installer v1.0.0"
    echo "      All-in-one Flutter for Termux (Android)"
    echo "    ============================================================"
    echo ""
    echo "    Install Flutter SDK + Android SDK + NDK natively on Termux."
    echo ""
    echo "    Usage: bash install.sh [OPTIONS]"
    echo ""
    echo "    Installation modes:"
    echo "      --all              Install everything (default)"
    echo "      --ndk-only         Install only Android NDK r29"
    echo "      --sdk-only         Install only Android SDK"
    echo "      --flutter-only     Install only Flutter SDK"
    echo ""
    echo "    Build options:"
    echo "      --build-engine     Build Flutter engine from source"
    echo "                         WARNING: Takes 1-4 hours on mobile device!"
    echo "      --skip-build       Skip engine compilation (default unless --build-engine)"
    echo "      --skip-patches     Skip applying Termux patches to Flutter"
    echo "      --debug            Build in debug mode (default)"
    echo "      --release          Build in release mode"
    echo "      --profile          Build in profile mode"
    echo ""
    echo "    Force options:"
    echo "      --force-ndk        Force re-download NDK"
    echo "      --force-sdk        Force re-download SDK"
    echo "      --force-flutter    Force re-clone Flutter"
    echo ""
    echo "    Other options:"
    echo "      -y, --yes          Skip all confirmation prompts"
    echo "      -v, --verbose      Show verbose output"
    echo "      --verify-only      Only run verification checks"
    echo "      --skip-env         Skip environment variable setup"
    echo "      --uninstall        Remove all installed components"
    echo "      -h, --help         Show this help message"
    echo ""
    echo "    Examples:"
    echo "      bash install.sh                      # Quick install (SDK + NDK + Flutter)"
    echo "      bash install.sh --build-engine       # Full install + engine build"
    echo "      bash install.sh --release            # Install + build release engine"
    echo "      bash install.sh --ndk-only           # Just install the NDK"
    echo "      bash install.sh --verify-only        # Check installation status"
    echo "      bash install.sh --uninstall          # Remove everything"
    echo ""
    echo "    What gets installed:"
    echo "      - Android NDK r29 (29.0.14206865) with Clang 21.0.0"
    echo "      - Android SDK (cmake 4.2.1, ninja 1.13.2, build-tools 35.0.0)"
    echo "      - OpenJDK 17"
    echo "      - Flutter SDK 3.44.8"
    echo "      - Environment variables and PATH configuration"
    echo ""
    echo "    After installation:"
    echo "      Restart your shell or run: source \${PREFIX}/etc/profile.d/flutter-dev.sh"
    echo "      Then run: flutter doctor -v"
    echo ""
}

# --- Pre-flight checks ---
preflight_checks() {
    step "Running pre-flight checks"

    # Check we're in Termux
    if ! is_termux; then
        fatal "This installer is designed for Termux on Android. Detected: $(uname -a)"
    fi

    # Check architecture
    local arch
    arch=$(detect_arch)
    if [ "$arch" != "aarch64" ]; then
        warn "This installer is tested for aarch64. Detected: ${arch}"
        if [ "$AUTO_YES" != "true" ]; then
            confirm "Continue anyway (may not work)?"
        fi
    fi
    success "Architecture: ${arch}"

    # Check Android API level
    local api
    api=$(detect_android_api)
    if [ "$api" != "unknown" ] && [ "$api" -lt "$MIN_ANDROID_API" ]; then
        fatal "Android API ${api} is too low. Minimum: ${MIN_ANDROID_API}"
    fi
    success "Android API: ${api}"

    # Check available disk space (need at least 5GB for full install)
    local avail_kb
    avail_kb=$(df -k "${HOME}" | tail -1 | awk '{print $4}')
    local avail_gb=$((avail_kb / 1024 / 1024))
    if [ "$avail_gb" -lt 5 ]; then
        warn "Only ${avail_gb}GB free. Full install needs ~5GB."
        if [ "$AUTO_YES" != "true" ]; then
            confirm "Continue anyway?"
        fi
    fi
    success "Disk space: ${avail_gb}GB available"

    success "Pre-flight checks passed"
}

# --- Display summary ---
show_summary() {
    echo ""
    echo -e "${BOLD}╔══════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BOLD}║         termux-flutter-installer v1.0.0                ║${NC}"
    echo -e "${BOLD}╚══════════════════════════════════════════════════════════╝${NC}"
    echo ""
    echo -e "  ${BOLD}Installation Summary:${NC}"
    echo "  ─────────────────────────────────────────"
    echo "  Flutter:     ${CYAN}${FLUTTER_VERSION}${NC}"
    echo "  NDK:         ${CYAN}${NDK_VERSION} (${NDK_VERSION_FULL})${NC}"
    echo "  SDK:         ${CYAN}cmake ${SDK_CMAKE_VERSION}, build-tools ${SDK_BUILD_TOOLS_VERSION}${NC}"
    echo "  Java:        ${CYAN}OpenJDK ${JAVA_VERSION}${NC}"
    echo "  Build mode:  ${CYAN}${BUILD_MODE}${NC}"
    echo "  Install to:  ${CYAN}${INSTALL_BASE}${NC}"
    echo ""
    echo -e "  ${BOLD}Components to install:${NC}"
    echo "  ─────────────────────────────────────────"
    echo "  [ ] Dependencies  "
    echo "  [ ] Android NDK   "
    echo "  [ ] Android SDK   "
    echo "  [ ] Flutter SDK   "
    if [ "${SKIP_BUILD}" != "true" ]; then
        echo "  [ ] Engine build  ${YELLOW}(1-4 hours!)${NC}"
    else
        echo "  [ ] Engine build  ${YELLOW}(skipped)${NC}"
    fi
    echo "  [ ] Environment   "
    echo "  [ ] Verification  "
    echo ""
}

# --- Uninstall ---
uninstall_all() {
    step "Uninstalling Flutter Development Environment"
    echo ""
    warn "This will remove:"
    echo "  - ${FLUTTER_DIR}"
    echo "  - ${NDK_DIR}"
    echo "  - ${SDK_DIR}"
    echo "  - ${ENV_FILE}"
    echo "  - ${TERMUX_BIN}/flutter"
    echo ""

    if [ "$AUTO_YES" != "true" ]; then
        confirm "Are you sure? This cannot be undone!"
    fi

    uninstall_flutter
    uninstall_ndk
    uninstall_sdk
    remove_environment

    if [ -f "${TERMUX_BIN}/flutter" ]; then
        rm -f "${TERMUX_BIN}/flutter"
    fi

    success "Uninstall complete"
    info "You may also want to remove: pkg remove openjdk-17 clang cmake ninja"
}

# --- Main installation ---
main_install() {
    show_summary

    if [ "$AUTO_YES" != "true" ]; then
        confirm "Proceed with installation?"
    fi

    # Step 1: Install dependencies
    install_core_deps

    # Step 2: Install Java
    install_java

    # Step 3: Install NDK
    case "${INSTALL_MODE}" in
        all|ndk)
            if [ "${FORCE_NDK}" = "true" ] || ! ndk_is_installed; then
                install_ndk
            else
                info "NDK already installed, skipping (use --force-ndk to reinstall)"
            fi
            ;;
    esac

    # Step 4: Install SDK
    case "${INSTALL_MODE}" in
        all|sdk)
            if [ "${FORCE_SDK}" = "true" ] || ! sdk_is_installed; then
                install_sdk
            else
                info "SDK already installed, skipping (use --force-sdk to reinstall)"
            fi
            ;;
    esac

    # Step 5: Install Flutter
    case "${INSTALL_MODE}" in
        all|flutter)
            if [ "${FORCE_FLUTTER}" = "true" ] || ! flutter_is_installed; then
                install_flutter
            else
                info "Flutter already installed, skipping (use --force-flutter to reinstall)"
            fi
            ;;
    esac

    # Step 6: Setup environment
    if [ "${SKIP_ENV}" != "true" ]; then
        setup_environment
    fi

    # Step 7: Verify
    verify_installation

    echo ""
    echo -e "${BOLD}╔══════════════════════════════════════════════════════════╗${NC}"
    echo -e "${BOLD}║              Installation Complete!                     ║${NC}"
    echo -e "${BOLD}╚══════════════════════════════════════════════════════════╝${NC}"
    echo ""
    echo -e "  ${GREEN}Next steps:${NC}"
    echo ""
    echo "  1. Restart your shell or run:"
    echo -e "     ${CYAN}source ${PREFIX}/etc/profile.d/flutter-dev.sh${NC}"
    echo ""
    echo "  2. Verify Flutter is working:"
    echo -e "     ${CYAN}flutter doctor -v${NC}"
    echo ""
    echo "  3. Create your first app:"
    echo -e "     ${CYAN}flutter create my_app${NC}"
    echo -e "     ${CYAN}cd my_app${NC}"
    echo -e "     ${CYAN}flutter run -d linux${NC}  # via Termux:X11"
    echo ""
    echo -e "  ${BOLD}For more info:${NC}"
    echo "  - Linux preview:  https://wiki.termux.com/wiki/Termux:X11"
    echo "  - Android deploy: https://docs.flutter.dev/deployment/android"
    echo "  - Flutter docs:   https://docs.flutter.dev"
    echo ""
}

# --- Entry point ---
main() {
    parse_args "$@"

    if [ "${VERBOSE}" = "true" ]; then
        set -x
    fi

    # Handle uninstall
    if [ "${UNINSTALL}" = "true" ]; then
        uninstall_all
        exit 0
    fi

    # Handle verify-only
    if [ "${VERIFY_ONLY}" = "true" ]; then
        preflight_checks
        verify_installation
        exit 0
    fi

    # Banner
    echo -e "${BOLD}"
    echo "    ╔══════════════════════════════════════════════╗"
    echo "    ║     termux-flutter-installer v1.0.0        ║"
    echo "    ║  Flutter + SDK + NDK for Termux (aarch64)  ║"
    echo "    ╚══════════════════════════════════════════════╝"
    echo -e "${NC}"

    preflight_checks
    main_install
}

# Run main with all arguments
main "$@"
