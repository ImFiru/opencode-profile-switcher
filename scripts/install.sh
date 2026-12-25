#!/usr/bin/env bash
# Installs the OpenCode Profile Switcher for Linux / macOS / WSL (bash & zsh).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(dirname "$SCRIPT_DIR")"
NO_SHELL=0

usage() {
  cat <<'EOF'
Usage: scripts/install.sh [--no-shell]

  --no-shell   Do not edit ~/.bashrc or ~/.zshrc; only install the plugin and launcher.
  -h, --help   Show this help.
EOF
}

for arg in "$@"; do
  case "$arg" in
    --no-shell) NO_SHELL=1 ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $arg" >&2; usage >&2; exit 2 ;;
  esac
done

for required in tui.ts package.json scripts/launcher.sh scripts/install.sh; do
  if [ ! -f "$REPO_ROOT/$required" ]; then
    echo "Missing '$required' in $REPO_ROOT. Run this script from a clone of the repository." >&2
    exit 1
  fi
done

BASE_CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
CONFIG_ROOT="$BASE_CONFIG/opencode"
PROFILES_ROOT="${OPENCODE_PROFILES_ROOT:-$HOME/.config/opencode-profiles}"
PLUGIN_DIR="$CONFIG_ROOT/plugins/opencode-profile"
LAUNCHER_DIR="$CONFIG_ROOT/profile-switcher"
LAUNCHER_DEST="$LAUNCHER_DIR/launcher.sh"

# 1. TUI plugin for the default profile (auto-discovered from plugins/<dir>).
mkdir -p "$PLUGIN_DIR" "$LAUNCHER_DIR"
install -m 0644 "$REPO_ROOT/tui.ts" "$PLUGIN_DIR/tui.ts"
install -m 0644 "$REPO_ROOT/package.json" "$PLUGIN_DIR/package.json"

# 2. Shell launcher.
install -m 0755 "$SCRIPT_DIR/launcher.sh" "$LAUNCHER_DEST"

# 3. Refresh the copy of the plugin stored inside every existing named profile.
updated=0
if [ -d "$PROFILES_ROOT" ]; then
  for dir in "$PROFILES_ROOT"/*; do
    [ -d "$dir" ] || continue
    name="${dir##*/}"
    case "$name" in
      .*|_*) continue ;;
    esac
    if [ -d "$dir/config/opencode" ] || [ -d "$dir/config/opencode/plugins/opencode-profile" ]; then
      target="$dir/config/opencode/plugins/opencode-profile"
      mkdir -p "$target"
      install -m 0644 "$REPO_ROOT/tui.ts" "$target/tui.ts"
      install -m 0644 "$REPO_ROOT/package.json" "$target/package.json"
      updated=$((updated + 1))
    fi
  done
fi
if [ "$updated" -gt 0 ]; then
  echo "Updated the switcher in $updated existing profile(s)."
fi

# 4. Load the launcher from the shell rc.
if [ "$NO_SHELL" -eq 0 ]; then
  escaped="${LAUNCHER_DIR//\'/\'\\\'\'}"
  block="# >>> opencode-profile-switcher >>>
OCP_LAUNCHER_DIR='$escaped'
if [ -f \"\$OCP_LAUNCHER_DIR/launcher.sh\" ]; then . \"\$OCP_LAUNCHER_DIR/launcher.sh\"; fi
# <<< opencode-profile-switcher <<<"

  patch_rc() {
    rc="$1"
    if [ ! -f "$rc" ]; then
      mkdir -p "$(dirname "$rc")"
      : > "$rc"
    fi
    tmp="$(mktemp)"
    awk '
      /^# >>> opencode-profile-switcher >>>/ { skip = 1; next }
      /^# <<< opencode-profile-switcher <<</ { skip = 0; next }
      skip != 1 { print }
    ' "$rc" > "$tmp"
    if [ -s "$tmp" ]; then
      # Make sure the existing content ends with a newline before the block.
      if [ "$(tail -c 1 "$tmp" | wc -l)" -eq 0 ]; then
        printf '\n' >> "$tmp"
      fi
      printf '\n%s\n' "$block" >> "$tmp"
    else
      printf '%s\n' "$block" >> "$tmp"
    fi
    cat "$tmp" > "$rc"
    rm -f "$tmp"
  }

  shell_name="$(basename "${SHELL:-bash}")"
  if [ -f "$HOME/.bashrc" ] || [ "$shell_name" = "bash" ]; then
    patch_rc "$HOME/.bashrc"
    rc_updated="$HOME/.bashrc"
  fi
  if [ -f "$HOME/.zshrc" ] || [ "$shell_name" = "zsh" ]; then
    patch_rc "$HOME/.zshrc"
    rc_updated="${rc_updated:-$HOME/.zshrc}"
  fi
else
  rc_updated=""
fi

# 5. Friendly warning if OpenCode is not reachable yet.
if ! command -v opencode >/dev/null 2>&1 && [ ! -x "$HOME/.opencode/bin/opencode" ] && [ ! -x "$HOME/.local/bin/opencode" ]; then
  echo "Note: opencode was not found in PATH or ~/.opencode/bin yet. Install OpenCode V2 before launching." >&2
fi

echo
echo "OpenCode Profile Switcher installed."
echo
echo "  Plugin   : $PLUGIN_DIR"
echo "  Launcher : $LAUNCHER_DEST"
if [ -n "$rc_updated" ]; then
  echo "  Shell rc : $rc_updated"
fi
echo "  Profiles : $PROFILES_ROOT"
echo
echo "Next steps:"
if [ -n "$rc_updated" ]; then
  echo "  1. Open a new shell tab (or run: source ~/.bashrc) so the opencode wrapper is loaded."
else
  echo "  1. Add this to your shell rc:  . '$LAUNCHER_DEST'"
fi
echo "  2. Restart OpenCode."
echo "  3. Inside OpenCode run: /profile"
echo "     From the shell run:   opencode work"
echo
