#!/usr/bin/env bash
# Removes the OpenCode Profile Switcher from Linux / macOS / WSL (bash & zsh).
set -euo pipefail

PURGE=0

usage() {
  cat <<'EOF'
Usage: scripts/uninstall.sh [--purge-profiles]

  --purge-profiles   Also delete ~/.config/opencode-profiles (sessions, credentials, configs).
                     This is destructive. Stop running profile services first.
  -h, --help         Show this help.
EOF
}

for arg in "$@"; do
  case "$arg" in
    --purge-profiles) PURGE=1 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $arg" >&2; usage >&2; exit 2 ;;
  esac
done

BASE_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
CONFIG_ROOT="$BASE_CONFIG/opencode"
PROFILES_ROOT="${OPENCODE_PROFILES_ROOT:-$HOME/.config/opencode-profiles}"
PLUGIN_DIR="$CONFIG_ROOT/plugins/opencode-profile"
LAUNCHER_DIR="$CONFIG_ROOT/profile-switcher"

if [ -d "$PLUGIN_DIR" ]; then
  rm -rf "$PLUGIN_DIR"
  echo "Removed plugin: $PLUGIN_DIR"
fi

if [ -d "$LAUNCHER_DIR" ]; then
  rm -rf "$LAUNCHER_DIR"
  echo "Removed launcher: $LAUNCHER_DIR"
fi

strip_rc() {
  rc="$1"
  [ -f "$rc" ] || return 0
  if grep -q '^# >>> opencode-profile-switcher >>>' "$rc" 2>/dev/null; then
    tmp="$(mktemp)"
    awk '
      /^# >>> opencode-profile-switcher >>>/ { skip = 1; next }
      /^# <<< opencode-profile-switcher <<</ { skip = 0; next }
      skip != 1 { print }
    ' "$rc" > "$tmp"
    cat "$tmp" > "$rc"
    rm -f "$tmp"
    echo "Removed launcher block from: $rc"
  fi
}

strip_rc "$HOME/.bashrc"
strip_rc "$HOME/.zshrc"

if [ "$PURGE" -eq 1 ] && [ -d "$PROFILES_ROOT" ]; then
  rm -rf "$PROFILES_ROOT"
  echo "Deleted profiles directory: $PROFILES_ROOT"
elif [ -d "$PROFILES_ROOT" ]; then
  echo "Profiles kept at: $PROFILES_ROOT"
  echo "  (pass --purge-profiles to delete them as well)"
fi

echo "OpenCode Profile Switcher uninstalled."
echo "The default OpenCode profile was not modified. Open a new shell to finish."
