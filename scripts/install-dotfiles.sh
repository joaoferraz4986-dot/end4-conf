#!/usr/bin/env bash
set -euo pipefail

PC="$1"
MATUGEN_SRC="$2"
shift 2 || true

FORCE=0
if [[ "${1:-}" == "--force" ]]; then
  FORCE=1
fi

CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}"
TARGET="$CONFIG/quickshell/end4-pC"
MATUGEN_TARGET="$CONFIG/matugen"
SHELL_CFG="$CONFIG/illogical-impulse/config.json"
COLORS_JSON="$STATE/quickshell/user/generated/colors.json"

mkdir -p \
  "$CONFIG/quickshell" \
  "$CONFIG/illogical-impulse/presets" \
  "$CONFIG/gtk-3.0" \
  "$CONFIG/gtk-4.0" \
  "$CONFIG/wezterm/colors" \
  "$CONFIG/nvim/lua" \
  "$CONFIG/btop/themes" \
  "$CONFIG/vesktop/themes" \
  "$STATE/quickshell/user/generated/wallpaper"

install_dir() {
  local src="$1"
  local dst="$2"
  if [[ -e "$dst" || -L "$dst" ]]; then
    if [[ "$FORCE" -eq 1 ]]; then
      rm -rf "$dst"
    else
      echo "[KEEP] $dst"
      return 0
    fi
  fi
  if [[ ! -e "$src" ]]; then
    echo "[ERROR] Missing source: $src" >&2
    exit 1
  fi
  cp -aT --no-preserve=ownership "$src" "$dst"
  find "$dst" \( -type f -o -type d \) -exec chmod u+w {} +
  echo "[INSTALLED] $dst"
}

install_dir "$PC" "$TARGET"
install_dir "$MATUGEN_SRC" "$MATUGEN_TARGET"

if [[ -f "$MATUGEN_TARGET/templates/kde/kde-material-you-colors-wrapper.sh" ]]; then
  chmod +x "$MATUGEN_TARGET/templates/kde/kde-material-you-colors-wrapper.sh"
fi

# Patch broken default app commands and enable online preset gallery.
if [[ -f "$SHELL_CFG" ]]; then
  tmp="$(mktemp)"
  jq '
    .apps.terminal = (if .apps.terminal == "kitty -1" then "wezterm" else .apps.terminal end) |
    .apps.update = (if .apps.update == "kitty --hold end4-update" then "wezterm start --always-new-process -- end4-update" else .apps.update end) |
    .apps.changePassword = (if (.apps.changePassword // "" | contains("kitty")) then "wezterm start --always-new-process -- passwd" else .apps.changePassword end) |
    .apps.volumeMixer = (if (.apps.volumeMixer // "" | contains("launch_first_available.sh")) then "pavucontrol" else .apps.volumeMixer end) |
    .apps.taskManager = (if .apps.taskManager == "plasma-systemmonitor --page-name Processes" then "wezterm start --always-new-process -- btop" else .apps.taskManager end) |
    .profile.onlinePresets = true
  ' "$SHELL_CFG" > "$tmp" && mv "$tmp" "$SHELL_CFG"
fi

# Generate Material 3 palettes when missing or on --force.
if [[ "$FORCE" -eq 1 || ! -s "$COLORS_JSON" ]]; then
  WALL="$HOME/Pictures/Wallpapers/random_wallpaper.jpg"
  if [[ -f "$WALL" ]]; then
    matugen -c "$MATUGEN_TARGET/config.toml" --source-color-index 0 image "$WALL" --mode dark || true
  else
    matugen -c "$MATUGEN_TARGET/config.toml" --source-color-index 0 color hex "#6750A4" --mode dark || true
  fi
fi
