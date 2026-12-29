#!/usr/bin/env bash
set -euo pipefail

PLUGIN_NAME="agy-progress-tracker"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET="auto"
UNINSTALL=0

usage() {
  cat <<EOF
Usage: ./install.sh [--target auto|t3code|standalone|all] [--uninstall]

Options:
  --target      Where to install/uninstall (default: auto)
  --uninstall   Remove the plugin instead of installing
  -h, --help    Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --target)
      TARGET="${2:-auto}"
      shift 2
      ;;
    --uninstall)
      UNINSTALL=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage
      exit 1
      ;;
  esac
done

TARGET_DIRS=()
T3_ROOT="$HOME/.t3/userdata/providers/antigravity"
STANDALONE_CFG="$HOME/.gemini/config"

if [[ "$TARGET" == "auto" || "$TARGET" == "t3code" || "$TARGET" == "all" ]]; then
  if [[ -d "$T3_ROOT" ]]; then
    for d in "$T3_ROOT"/*/config; do
      [[ -d "$d" ]] && TARGET_DIRS+=("$d")
    done
  fi
fi

if [[ "$TARGET" == "standalone" || "$TARGET" == "all" || ( "$TARGET" == "auto" && -d "$STANDALONE_CFG" ) ]]; then
  TARGET_DIRS+=("$STANDALONE_CFG")
fi

if [[ ${#TARGET_DIRS[@]} -eq 0 ]]; then
  echo "Error: No Antigravity config directory found." >&2
  echo "Sign in to Antigravity in T3 Code at least once, or run with --target standalone." >&2
  exit 1
fi

if [[ "$UNINSTALL" -eq 1 ]]; then
  for cfg in "${TARGET_DIRS[@]}"; do
    dest="$cfg/plugins/$PLUGIN_NAME"
    if [[ -d "$dest" ]]; then
      rm -rf "$dest"
      echo "[Removed] $dest"
    else
      echo "[Skip] Not installed at $dest"
    fi
  done
  echo "Done. Restart T3 Code or start a new Antigravity thread to apply."
  exit 0
fi

if ! command -v node >/dev/null 2>&1; then
  echo "Error: Node.js ('node') was not found in PATH. Please install Node.js 18+ first." >&2
  exit 1
fi
echo "Detected Node.js: $(node -v)"

FILES=(
  "plugin.json"
  "hooks.json"
  "hooks/progress-reminder.mjs"
  "rules/AGENTS.md"
)

for cfg in "${TARGET_DIRS[@]}"; do
  dest="$cfg/plugins/$PLUGIN_NAME"
  mkdir -p "$dest/hooks" "$dest/rules"
  for rel in "${FILES[@]}"; do
    cp "$SCRIPT_DIR/$rel" "$dest/$rel"
  done

  # Smoke test hook execution from the plugin root
  test_out="$(cd "$dest" && printf '{"invocationNum":2,"hookEventName":"PreInvocation"}' | node ./hooks/progress-reminder.mjs)"
  if [[ "$test_out" != *'"injectSteps"'* ]]; then
    echo "Error: Hook smoke test failed in $dest (output: $test_out)" >&2
    exit 1
  fi
  echo "[Installed & Verified] $dest"
done

echo ""
echo "Installation complete! Restart T3 Code or open a new Antigravity thread to activate."
