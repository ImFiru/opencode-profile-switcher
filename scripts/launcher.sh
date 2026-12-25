# OpenCode Profile Switcher - bash/zsh launcher (Linux, macOS, WSL).
#
# Loaded from your shell rc. Gives you:
#   opencode                 -> default profile
#   opencode work            -> "work" profile (created on first use)
#   opencode --profile work  -> explicit form, e.g. `opencode --profile work run "..."`
#   /profile                 -> in-TUI switcher (TUI plugin, separate file)
#   ocp [name] | list | create <name> | delete <name> | path <name>

OCP_LAUNCHER_DIR="${OCP_LAUNCHER_DIR:-$HOME/.config/opencode/profile-switcher}"
_OCP_PLUGIN_SOURCE="$(dirname "$OCP_LAUNCHER_DIR")/plugins/opencode-profile"

_ocp_root() {
  if [ -n "${OPENCODE_PROFILES_ROOT:-}" ]; then
    printf '%s\n' "$OPENCODE_PROFILES_ROOT"
  else
    printf '%s\n' "$HOME/.config/opencode-profiles"
  fi
}

_ocp_valid_name() {
  case "${1:-}" in
    ''|default) return 1 ;;
  esac
  printf '%s' "$1" | grep -Eq '^[A-Za-z0-9][A-Za-z0-9._-]{0,40}$'
}

_ocp_is_subcommand() {
  case "${1:-}" in
    upgrade|update|uninstall|acp|api|debug|auth|mcp|plugin|models|stats|mini|run|session|service|reload|machine|pair|serve|help|--help|-h|--version|-v)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

_ocp_profile_exists() {
  case "${1:-}" in
    default) return 0 ;;
  esac
  _ocp_valid_name "${1:-}" || return 1
  [ -d "$(_ocp_root)/$1" ]
}

_ocp_find_bin() {
  if [ -n "${OCP_OPENCODE_BIN_REAL:-}" ] && [ -x "$OCP_OPENCODE_BIN_REAL" ]; then
    printf '%s\n' "$OCP_OPENCODE_BIN_REAL"
    return 0
  fi
  local exe=""
  if [ -n "${BASH_VERSION:-}" ]; then
    exe="$(type -P opencode 2>/dev/null || true)"
  elif [ -n "${ZSH_VERSION:-}" ]; then
    exe="$(whence -p opencode 2>/dev/null || true)"
  else
    exe="$(command -v opencode 2>/dev/null || true)"
  fi
  case "$exe" in
    /*)
      if [ -x "$exe" ]; then
        printf '%s\n' "$exe"
        return 0
      fi
      ;;
  esac
  local candidate
  for candidate in \
    "$HOME/.opencode/bin/opencode" \
    "$HOME/.local/bin/opencode" \
    /usr/local/bin/opencode \
    /usr/bin/opencode \
    /opt/homebrew/bin/opencode; do
    if [ -x "$candidate" ]; then
      printf '%s\n' "$candidate"
      return 0
    fi
  done
  return 1
}

_ocp_port_free() {
  command -v python3 >/dev/null 2>&1 || return 0
  python3 - "$1" <<'PY'
import socket
import sys
s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
try:
    s.bind(("127.0.0.1", int(sys.argv[1])))
except OSError:
    sys.exit(1)
finally:
    s.close()
PY
}

_ocp_allocate_port() {
  local root used dir file p port
  root="$(_ocp_root)"
  used=" "
  for dir in "$root"/*; do
    [ -d "$dir" ] || continue
    file="$dir/config/opencode/service.json"
    [ -f "$file" ] || continue
    p="$(sed -n 's/.*"port"[[:space:]]*:[[:space:]]*\([0-9][0-9]*\).*/\1/p' "$file" | head -n 1)"
    if [ -n "$p" ]; then
      used="$used$p "
    fi
  done
  port=29000
  while [ "$port" -le 29999 ]; do
    case "$used" in
      *" $port "*) ;;
      *)
        if _ocp_port_free "$port"; then
          printf '%s\n' "$port"
          return 0
        fi
        ;;
    esac
    port=$((port + 1))
  done
  return 1
}

_ocp_copy_plugin() {
  local dest="$1"
  [ -d "$_OCP_PLUGIN_SOURCE" ] || return 0
  mkdir -p "$dest" || return 1
  cp -R "$_OCP_PLUGIN_SOURCE/." "$dest/" 2>/dev/null || cp "$_OCP_PLUGIN_SOURCE"/* "$dest/" 2>/dev/null || true
}

_ocp_new_profile() {
  local name="$1" root pdir plugin_dest service port
  if ! _ocp_valid_name "$name"; then
    printf "Invalid profile name '%s'. Use letters, digits, '.', '_' or '-'.\n" "$name" >&2
    return 2
  fi
  root="$(_ocp_root)"
  pdir="$root/$name"
  service="$pdir/config/opencode/service.json"
  plugin_dest="$pdir/config/opencode/plugins/opencode-profile"
  if [ ! -d "$pdir" ]; then
    mkdir -p "$pdir/config/opencode/plugins" "$pdir/data" "$pdir/state" "$pdir/cache" || return 1
    _ocp_copy_plugin "$plugin_dest"
    port="$(_ocp_allocate_port)" || {
      printf 'No free port found for the new profile (29000-29999).\n' >&2
      rm -rf "$pdir"
      return 1
    }
    printf '{"port":%s}\n' "$port" > "$service"
    printf "Created OpenCode profile '%s' at %s\n" "$name" "$pdir" >&2
    return 0
  fi
  # Repair a partially existing profile.
  if [ ! -d "$plugin_dest" ]; then
    _ocp_copy_plugin "$plugin_dest"
  fi
  if [ ! -f "$service" ]; then
    mkdir -p "$pdir/config/opencode" "$pdir/data" "$pdir/state" "$pdir/cache"
    port="$(_ocp_allocate_port)" || {
      printf 'No free port found for the new profile (29000-29999).\n' >&2
      return 1
    }
    printf '{"port":%s}\n' "$port" > "$service"
  fi
}

_ocp_stop_profile_service() {
  local name="$1" exe root pdir port pid
  exe="$(_ocp_find_bin)" || return 0
  root="$(_ocp_root)"
  pdir="$root/$name"
  if [ -f "$pdir/state/opencode/service.json" ] || [ -d "$pdir/config/opencode" ]; then
    (
      export XDG_CONFIG_HOME="$pdir/config"
      export XDG_DATA_HOME="$pdir/data"
      export XDG_STATE_HOME="$pdir/state"
      export XDG_CACHE_HOME="$pdir/cache"
      export OPENCODE_PROFILE="$name"
      export OPENCODE_PROFILES_ROOT="$root"
      export OCP_OPENCODE_BIN="$exe"
      "$exe" service stop >/dev/null 2>&1 || true
    )
  fi
  # Fallback for a partially deleted profile: stop an opencode listener on its saved port.
  if [ -f "$pdir/config/opencode/service.json" ] && command -v ss >/dev/null 2>&1; then
    port="$(sed -n 's/.*"port"[[:space:]]*:[[:space:]]*\([0-9][0-9]*\).*/\1/p' "$pdir/config/opencode/service.json" | head -n 1)"
    if [ -n "$port" ]; then
      pid="$(ss -ltnp 2>/dev/null | grep ":$port " | sed -n 's/.*pid=\([0-9]*\).*/\1/p' | head -n 1)"
      if [ -n "$pid" ] && ps -p "$pid" -o comm= 2>/dev/null | grep -q '^opencode'; then
        kill "$pid" 2>/dev/null || true
      fi
    fi
  fi
}

_ocp_export_default() {
  if [ -n "$2" ]; then
    export "$1=$2"
  else
    unset "$1"
  fi
}

opencode() {
  local profile=default root exe base_cfg base_data base_state base_cache pdir
  root="$(_ocp_root)"

  if [ $# -gt 0 ]; then
    case "$1" in
      --profile)
        if [ $# -lt 2 ]; then
          printf 'Usage: opencode --profile <name> [opencode args...]\n' >&2
          return 2
        fi
        profile="$2"
        shift 2
        if [ "$profile" != default ] && ! _ocp_profile_exists "$profile"; then
          if ! _ocp_valid_name "$profile"; then
            printf "Invalid profile name '%s'. Use letters, digits, '.', '_' or '-'.\n" "$profile" >&2
            return 2
          fi
          _ocp_new_profile "$profile" || return $?
        fi
        ;;
      --profile=*)
        profile="${1#--profile=}"
        shift
        if [ "$profile" != default ] && ! _ocp_profile_exists "$profile"; then
          if ! _ocp_valid_name "$profile"; then
            printf "Invalid profile name '%s'. Use letters, digits, '.', '_' or '-'.\n" "$profile" >&2
            return 2
          fi
          _ocp_new_profile "$profile" || return $?
        fi
        ;;
      default)
        profile=default
        shift
        ;;
      *)
        if _ocp_profile_exists "$1"; then
          profile="$1"
          shift
        elif _ocp_valid_name "$1" && ! _ocp_is_subcommand "$1" && [ ! -e "$1" ]; then
          # `opencode work` when no such file/directory exists: treat it as a profile shortcut.
          profile="$1"
          shift
          _ocp_new_profile "$profile" || return $?
        else
          profile=default
        fi
        ;;
    esac
  fi

  exe="$(_ocp_find_bin)" || {
    printf 'opencode was not found in PATH or ~/.opencode/bin.\n' >&2
    return 127
  }

  # Capture the shell's default XDG values so the TUI plugin can return to `default`.
  if [ "${OPENCODE_PROFILE:-default}" != default ]; then
    base_cfg="${OPENCODE_DEFAULT_XDG_CONFIG_HOME-}"
    base_data="${OPENCODE_DEFAULT_XDG_DATA_HOME-}"
    base_state="${OPENCODE_DEFAULT_XDG_STATE_HOME-}"
    base_cache="${OPENCODE_DEFAULT_XDG_CACHE_HOME-}"
  else
    base_cfg="${XDG_CONFIG_HOME-}"
    base_data="${XDG_DATA_HOME-}"
    base_state="${XDG_STATE_HOME-}"
    base_cache="${XDG_CACHE_HOME-}"
  fi

  (
    if [ "$profile" != default ]; then
      pdir="$root/$profile"
      export XDG_CONFIG_HOME="$pdir/config"
      export XDG_DATA_HOME="$pdir/data"
      export XDG_STATE_HOME="$pdir/state"
      export XDG_CACHE_HOME="$pdir/cache"
    fi
    export OPENCODE_PROFILE="$profile"
    export OPENCODE_PROFILES_ROOT="$root"
    export OCP_OPENCODE_BIN="$exe"
    _ocp_export_default OPENCODE_DEFAULT_XDG_CONFIG_HOME "$base_cfg"
    _ocp_export_default OPENCODE_DEFAULT_XDG_DATA_HOME "$base_data"
    _ocp_export_default OPENCODE_DEFAULT_XDG_STATE_HOME "$base_state"
    _ocp_export_default OPENCODE_DEFAULT_XDG_CACHE_HOME "$base_cache"
    exec "$exe" "$@"
  )
}

ocp() {
  local root name dir
  root="$(_ocp_root)"
  case "${1:-list}" in
    list)
      printf '%s\n' 'default  (standard OpenCode folders)'
      if [ -d "$root" ]; then
        for dir in "$root"/*; do
          [ -d "$dir" ] || continue
          name="${dir##*/}"
          case "$name" in
            .*|_*) continue ;;
          esac
          _ocp_valid_name "$name" || continue
          printf '%s  %s\n' "$name" "$dir"
        done
      fi
      ;;
    create)
      if [ -z "${2:-}" ]; then
        printf 'Usage: ocp create <name>\n' >&2
        return 2
      fi
      if _ocp_profile_exists "$2"; then
        printf "Profile '%s' already exists.\n" "$2"
        return 0
      fi
      _ocp_new_profile "$2"
      ;;
    delete)
      if [ -z "${2:-}" ]; then
        printf 'Usage: ocp delete <name>\n' >&2
        return 2
      fi
      if [ "$2" = default ]; then
        printf "The 'default' profile cannot be deleted.\n" >&2
        return 1
      fi
      if ! _ocp_profile_exists "$2"; then
        printf "Profile '%s' does not exist.\n" "$2" >&2
        return 1
      fi
      _ocp_stop_profile_service "$2"
      rm -rf "$root/$2" 2>/dev/null || true
      if [ -d "$root/$2" ]; then
        printf "Profile '%s' is still in use and could not be deleted. Close any OpenCode TUI using it, stop its service with 'opencode %s service stop', and try again.\n" "$2" "$2" >&2
        return 1
      fi
      printf "Removed OpenCode profile '%s'.\n" "$2"
      ;;
    path)
      if [ -z "${2:-}" ]; then
        printf 'Usage: ocp path <name>\n' >&2
        return 2
      fi
      if [ "$2" = default ]; then
        printf '%s\n' "${XDG_CONFIG_HOME:-$HOME/.config}/opencode"
      elif _ocp_profile_exists "$2"; then
        printf '%s\n' "$root/$2"
      else
        printf "Profile '%s' does not exist.\n" "$2" >&2
        return 1
      fi
      ;;
    help|-h|--help)
      printf '%s\n' 'Usage: ocp [name] | ocp list | ocp create <name> | ocp delete <name> | ocp path <name>'
      printf '%s\n' 'Switch in a terminal with: opencode <name>   (or: opencode --profile <name> [args...])'
      printf '%s\n' 'Inside OpenCode: type /profile or use the command palette -> "Switch profile".'
      ;;
    *)
      if _ocp_valid_name "$1"; then
        if ! _ocp_profile_exists "$1"; then
          _ocp_new_profile "$1" || return $?
        fi
        opencode "$@"
      else
        printf "Unknown command or invalid profile name: '%s'\n" "$1" >&2
        printf '%s\n' 'Usage: ocp [name] | ocp list | ocp create <name> | ocp delete <name> | ocp path <name>' >&2
        return 2
      fi
      ;;
  esac
}
