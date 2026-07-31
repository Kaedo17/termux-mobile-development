#!/data/data/com.termux/files/usr/bin/sh
# ==============================================================================
# Common utilities: logging, colors, error handling, platform detection
# ==============================================================================

# --- Colors ---
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
BOLD='\033[1m'
NC='\033[0m' # No Color

# --- Logging ---
info() {
    echo -e "${BLUE}[INFO]${NC} $*"
}

success() {
    echo -e "${GREEN}[OK]${NC} $*"
}

warn() {
    echo -e "${YELLOW}[WARN]${NC} $*"
}

error() {
    echo -e "${RED}[ERROR]${NC} $*" >&2
}

fatal() {
    echo -e "${RED}[FATAL]${NC} $*" >&2
    exit 1
}

step() {
    echo ""
    echo -e "${BOLD}${CYAN}==> $*${NC}"
    echo "────────────────────────────────────────"
}

# --- Error handling ---
set -e
trap 'error "Script failed at line $LINENO. Exit code: $?"' ERR

# --- Platform detection ---
detect_arch() {
    local arch
    arch=$(dpkg --print-architecture 2>/dev/null || echo "unknown")
    echo "$arch"
}

detect_android_api() {
    local api
    api=$(getprop ro.build.version.sdk 2>/dev/null || echo "unknown")
    echo "$api"
}

is_termux() {
    [ -d "/data/data/com.termux" ] && [ -n "$PREFIX" ]
}

is_aarch64() {
    [ "$(detect_arch)" = "aarch64" ]
}

# --- Utility functions ---
require_cmd() {
    local cmd="$1"
    if ! command -v "$cmd" >/dev/null 2>&1; then
        fatal "Required command '$cmd' not found. Please install it first."
    fi
}

check_cmd() {
    local cmd="$1"
    command -v "$cmd" >/dev/null 2>&1
}

confirm() {
    local prompt="${1:-Continue?}"
    echo -n -e "${YELLOW}${prompt} [Y/n]: ${NC}"
    read -r response
    case "$response" in
        [nN][oO]|[nN])
            echo "Aborted."
            exit 0
            ;;
        *)
            return 0
            ;;
    esac
}

download_file() {
    local url="$1"
    local dest="$2"

    info "Downloading: $(basename "$dest")"
    if check_cmd curl; then
        curl -L --progress-bar -o "$dest" "$url"
    elif check_cmd wget; then
        wget --show-progress -O "$dest" "$url"
    else
        fatal "Neither curl nor wget found. Cannot download files."
    fi
}

extract_archive() {
    local archive="$1"
    local dest="$2"

    info "Extracting: $(basename "$archive") -> $dest"
    mkdir -p "$dest"

    case "$archive" in
        *.7z)
            if check_cmd 7z; then
                7z x "$archive" -o"$dest" -y
            elif check_cmd 7zz; then
                7zz x "$archive" -o"$dest" -y
            else
                fatal "7z not found. Install with: pkg install p7zip"
            fi
            ;;
        *.tar.xz|*.txz)
            tar xf "$archive" -C "$dest" --xz
            ;;
        *.tar.gz|*.tgz)
            tar xzf "$archive" -C "$dest"
            ;;
        *.tar.bz2)
            tar xjf "$archive" -C "$dest"
            ;;
        *.zip)
            unzip -qo "$archive" -d "$dest"
            ;;
        *)
            fatal "Unknown archive format: $archive"
            ;;
    esac
}

dir_size_human() {
    local dir="$1"
    du -sh "$dir" 2>/dev/null | cut -f1
}

# --- Termux package helpers ---
pkg_install() {
    local packages="$*"
    info "Installing Termux packages: $packages"
    yes | pkg install -y $packages 2>/dev/null || {
        warn "pkg install had issues, retrying with apt..."
        yes | apt install -y $packages
    }
}

pkg_update() {
    info "Updating Termux package lists..."
    pkg update -y 2>/dev/null || apt update -y
}
