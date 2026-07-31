#!/data/data/com.termux/files/usr/bin/sh
# ==============================================================================
# Post-installation verification
# ==============================================================================

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"
. "${SCRIPT_DIR}/../config.sh"
. "${SCRIPT_DIR}/common.sh"

verify_installation() {
    step "Verifying installation"

    local pass=0
    local fail=0

    # Check Java
    echo -n "  Java (${JAVA_VERSION}): "
    if java -version 2>&1 | grep -q "openjdk"; then
        echo -e "${GREEN}OK${NC}"
        pass=$((pass + 1))
    else
        echo -e "${RED}FAIL${NC}"
        fail=$((fail + 1))
    fi

    # Check NDK
    echo -n "  NDK (${NDK_VERSION}): "
    if [ -d "${NDK_DIR}" ]; then
        echo -e "${GREEN}OK${NC} (${NDK_DIR})"
        pass=$((pass + 1))
    else
        echo -e "${RED}FAIL${NC}"
        fail=$((fail + 1))
    fi

    # Check SDK
    echo -n "  Android SDK: "
    if [ -d "${SDK_DIR}/platform-tools" ]; then
        echo -e "${GREEN}OK${NC} (${SDK_DIR})"
        pass=$((pass + 1))
    else
        echo -e "${RED}FAIL${NC}"
        fail=$((fail + 1))
    fi

    # Check Flutter
    echo -n "  Flutter (${FLUTTER_VERSION}): "
    if flutter_is_installed; then
        echo -e "${GREEN}OK${NC} (${FLUTTER_DIR})"
        pass=$((pass + 1))
    else
        echo -e "${RED}FAIL${NC}"
        fail=$((fail + 1))
    fi

    # Check clang
    echo -n "  Clang: "
    if command -v clang >/dev/null 2>&1; then
        echo -e "${GREEN}OK${NC} ($(clang --version | head -n1))"
        pass=$((pass + 1))
    else
        echo -e "${RED}FAIL${NC}"
        fail=$((fail + 1))
    fi

    # Check git
    echo -n "  Git: "
    if command -v git >/dev/null 2>&1; then
        echo -e "${GREEN}OK${NC} ($(git --version))"
        pass=$((pass + 1))
    else
        echo -e "${RED}FAIL${NC}"
        fail=$((fail + 1))
    fi

    # Check Python
    echo -n "  Python: "
    if command -v python >/dev/null 2>&1; then
        echo -e "${GREEN}OK${NC} ($(python --version 2>&1))"
        pass=$((pass + 1))
    else
        echo -e "${YELLOW}WARN${NC} (optional)"
    fi

    # Check depot_tools
    echo -n "  depot_tools: "
    if [ -d "${DEPOT_TOOLS_DIR}" ] && command -v gclient >/dev/null 2>&1; then
        echo -e "${GREEN}OK${NC}"
        pass=$((pass + 1))
    else
        echo -e "${YELLOW}WARN${NC} (only needed for engine builds)"
    fi

    # Summary
    echo ""
    echo "  Results: ${GREEN}${pass} passed${NC}, ${RED}${fail} failed${NC}"

    if [ "$fail" -gt 0 ]; then
        warn "Some components failed verification."
        warn "Run 'flutter doctor -v' for detailed diagnostics."
        return 1
    else
        success "All components verified successfully!"
        return 0
    fi
}

run_flutter_doctor() {
    step "Running flutter doctor"
    if flutter_is_installed; then
        "${FLUTTER_DIR}/bin/flutter" doctor -v
    else
        warn "Flutter is not installed. Run the installer first."
    fi
}
