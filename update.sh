#!/bin/bash
# ============================================================================
#  MangaTranslator Update Script (Linux/macOS)
# ============================================================================
#  This script will:
#    1. Fetch the latest version from GitHub
#    2. Apply the update (reset to latest)
#    3. Update Python dependencies
# ============================================================================

set -e

# --- Configuration ---
REPO_DIR="MangaTranslator"
REMOTE_NAME="origin"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"

# --- Colors for output ---
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# ============================================================================
# Helper Functions
# ============================================================================

print_header() {
    echo ""
    echo -e "${BLUE}========================================${NC}"
    echo -e "${BLUE} $1${NC}"
    echo -e "${BLUE}========================================${NC}"
    echo ""
}

print_step() {
    echo ""
    echo -e "${BLUE}[$1] $2${NC}"
    echo "----------------------------------------"
}

print_ok() {
    echo -e "${GREEN}[OK]${NC} $1"
}

print_warn() {
    echo -e "${YELLOW}[!!]${NC} $1"
}

print_error() {
    echo -e "${RED}[ERROR]${NC} $1"
}

# ============================================================================
# Welcome Screen
# ============================================================================

clear
print_header "MangaTranslator Updater"

echo "This script will update MangaTranslator to the latest version."
echo ""
echo "Note: Any local changes to the application files will be overwritten."
echo "      Your settings and saved files in 'output/' are preserved."
echo ""
read -p "Press Enter to continue..."

# ============================================================================
# Verify Directory Structure
# ============================================================================

cd "$SCRIPT_DIR"

if [ ! -d "$REPO_DIR" ]; then
    print_error "The '$REPO_DIR' folder was not found."
    echo ""
    echo "Please ensure this script is in the same folder as the '$REPO_DIR' directory."
    exit 1
fi

cd "$REPO_DIR"

# --- Check for Git ---
if ! command -v git &> /dev/null; then
    print_error "Git is not installed!"
    echo ""
    echo "Git is required for updating MangaTranslator."
    echo ""
    echo "Please install Git:"
    case "$(uname -s)" in
        Linux*)
            echo "  Ubuntu/Debian: sudo apt install git"
            echo "  Fedora:        sudo dnf install git"
            echo "  Arch:          sudo pacman -S git"
            ;;
        Darwin*)
            echo "  macOS: xcode-select --install"
            echo "  Or:    brew install git"
            ;;
    esac
    echo ""
    exit 1
fi

# --- Determine Python executable ---
PYTHON_EXE=""
if [ -f "./runtime/bin/python3" ]; then
    PYTHON_EXE="./runtime/bin/python3"
elif [ -f "./runtime/bin/python" ]; then
    PYTHON_EXE="./runtime/bin/python"
elif command -v python3 &> /dev/null; then
    PYTHON_EXE="python3"
elif command -v python &> /dev/null; then
    PYTHON_EXE="python"
else
    print_error "Python not found!"
    echo "Please run setup.sh first to configure Python."
    exit 1
fi

# --- Get current version ---
echo ""
echo "Checking current version..."
CURRENT_COMMIT=$(git rev-parse --short HEAD 2>/dev/null || echo "unknown")
echo "Current commit: $CURRENT_COMMIT"

# ============================================================================
# Step 1: Fetch latest version
# ============================================================================

print_step "1/3" "Fetching latest version from GitHub..."

if ! git fetch -q "$REMOTE_NAME" --tags; then
    print_error "Failed to fetch updates from GitHub."
    echo ""
    echo "Please check:"
    echo "  - Your internet connection"
    echo "  - GitHub accessibility"
    exit 1
fi

# Get the latest tag (sorted by version)
LATEST_TAG=$(git tag --sort=-v:refname | head -n 1)

if [ -z "$LATEST_TAG" ]; then
    print_error "No tags found in the repository."
    echo ""
    echo "Unable to determine the latest version."
    exit 1
fi

REMOTE_COMMIT=$(git rev-parse --short "$LATEST_TAG" 2>/dev/null || echo "unknown")

if [ "$CURRENT_COMMIT" = "$REMOTE_COMMIT" ]; then
    echo ""
    print_ok "You already have the latest version ($LATEST_TAG - $CURRENT_COMMIT)."
    echo ""
    echo "No update needed."
    exit 0
fi

echo "New version available: $LATEST_TAG ($REMOTE_COMMIT)"

# ============================================================================
# Step 2: Apply update
# ============================================================================

print_step "2/3" "Applying update..."

git config advice.detachedHead false
if ! git checkout -q --force "$LATEST_TAG"; then
    print_error "Failed to apply update."
    echo ""
    echo "Please try again, or manually update by re-downloading the portable package."
    exit 1
fi

print_ok "Update applied successfully."

# ============================================================================
# Step 3: Update dependencies
# ============================================================================

print_step "3/3" "Updating dependencies..."

if ! "$PYTHON_EXE" -m pip install --no-warn-script-location -r requirements.txt; then
    print_warn "Some dependencies may not have updated correctly."
    echo ""
    echo "The application may still work. If you encounter issues,"
    echo "please run setup.sh again."
fi

# ============================================================================
# Update Complete
# ============================================================================

print_header "Update Complete!"

echo "Updated from $CURRENT_COMMIT to $LATEST_TAG ($REMOTE_COMMIT)"
echo ""
echo "You can now start MangaTranslator using:"
echo "  ./$REPO_DIR/start-webui.sh"
echo ""
