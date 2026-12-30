#!/usr/bin/env bash
set -Eeuo pipefail

XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
source_file="${END4_COLORS_FILE:-$XDG_STATE_HOME/quickshell/user/generated/colors.json}"
scss_file="${END4_SCSS_FILE:-$XDG_STATE_HOME/quickshell/user/generated/material_colors.scss}"
theme_root="${LIVARA_THEME_ROOT:-$XDG_STATE_HOME/livara/theme}"
variant="${LIVARA_PALETTE_VARIANT:-wallpaper}"

if [[ ! "$variant" =~ ^[a-zA-Z0-9_.-]+$ ]]; then
  printf 'Invalid palette variant: %s\n' "$variant" >&2
  exit 2
fi

lock_file="${LIVARA_LOCK_FILE:-$XDG_STATE_HOME/livara/theme-sync.lock}"
if [[ "${LIVARA_LOCK_HELD:-0}" != 1 ]]; then
  mkdir -p "$(dirname "$lock_file")"
  exec 9>"$lock_file"
  if ! flock -n 9; then
    printf 'theme synchronization already running; skipping end4 palette bridge\n' >&2
    exit 0
  fi
fi

if [[ ! -s "$source_file" ]]; then
  if [[ "${LIVARA_REQUIRE_END4:-0}" == 1 ]]; then
    printf 'end4-pC palette source is missing: %s\n' "$source_file" >&2
    exit 1
  fi
  exit 0
fi

command -v jq >/dev/null 2>&1 || exit 1

scss_color() {
  local name="$1"
  local fallback="$2"
  local val=""
  if [[ -s "$scss_file" ]]; then
    val="$(grep -E "^\$${name}:" "$scss_file" | head -n1 | sed -E 's/^[^:]+:[[:space:]]*(#[0-9A-Fa-f]{6}).*$/\1/' || true)"
  fi
  if [[ "$val" =~ ^#[0-9A-Fa-f]{6}$ ]]; then
    printf '%s' "${val,,}"
  else
    printf '%s' "${fallback,,}"
  fi
}

m3_color() {
  local key="$1"
  local val
  val="$(jq -er --arg k "$key" '.[$k] // error("missing color: " + $k)' "$source_file")"
  if [[ ! "$val" =~ ^#[0-9A-Fa-f]{6}$ ]]; then
    printf 'Invalid hex color for %s: %s\n' "$key" "$val" >&2
    exit 1
  fi
  printf '%s' "${val,,}"
}

# Validate required Material 3 keys from end4-pC / Matugen colors.json.
for key in background on_background surface on_surface surface_variant on_surface_variant \
  surface_container_lowest surface_container_low surface_container surface_container_high \
  surface_container_highest surface_bright primary primary_container on_primary \
  secondary secondary_container on_secondary tertiary tertiary_container on_tertiary \
  error on_error outline outline_variant; do
  m3_color "$key" >/dev/null
done

primary_hex="$(m3_color primary)"
secondary_hex="$(m3_color secondary)"
tertiary_hex="$(m3_color tertiary)"
error_hex="$(m3_color error)"
prim_fixed_hex="$(m3_color primary_fixed_dim)"
tert_fixed_hex="$(m3_color tertiary_fixed)"
sec_fixed_hex="$(m3_color secondary_fixed_dim)"

term_red="$(scss_color term1 "$error_hex")"
term_green="$(scss_color term2 "$tertiary_hex")"
term_yellow="$(scss_color term3 "$sec_fixed_hex")"
term_blue="$(scss_color term4 "$primary_hex")"
term_magenta="$(scss_color term5 "$tert_fixed_hex")"
term_cyan="$(scss_color term6 "$secondary_hex")"

mkdir -p "$theme_root"
tmpdir="$(mktemp -d "$theme_root/.end4-palette.XXXXXX")"
cleanup() { rm -rf "$tmpdir"; }
trap cleanup EXIT

atomic_install() {
  local src="$1" dst="$2" dst_dir tmp
  dst_dir="$(dirname "$dst")"
  mkdir -p "$dst_dir"
  tmp="$(mktemp "$dst_dir/.livara-theme.XXXXXX")"
  cat "$src" > "$tmp"
  chmod 0644 "$tmp"
  mv -f -- "$tmp" "$dst"
}

jq -n --slurpfile c "$source_file" \
  --arg t_red "$term_red" \
  --arg t_green "$term_green" \
  --arg t_yellow "$term_yellow" \
  --arg t_blue "$term_blue" \
  --arg t_magenta "$term_magenta" \
  --arg t_cyan "$term_cyan" \
  '
  def h($k): (($c[0][$k]) | ascii_downcase);
  {
    background: h("background"),
    on_background: h("on_background"),
    surface: h("surface"),
    on_surface: h("on_surface"),
    surface_variant: h("surface_container"),
    on_surface_variant: h("on_surface_variant"),
    surface_container_lowest: h("surface_container_lowest"),
    surface_container_low: h("surface_container_low"),
    surface_container: h("surface_container"),
    surface_container_high: h("surface_container_high"),
    surface_container_highest: h("surface_container_highest"),
    primary_container: h("primary_container"),
    secondary_container: h("secondary_container"),
    tertiary_container: h("tertiary_container"),
    outline: h("outline"),
    outline_variant: h("outline_variant"),
    base: h("surface"),
    mantle: h("surface_container_low"),
    crust: h("surface_container_lowest"),
    surface0: h("surface_container"),
    surface1: h("surface_container_high"),
    surface2: h("surface_container_highest"),
    surface3: h("surface_bright"),
    text: h("on_surface"),
    subtext0: h("on_surface_variant"),
    subtext1: h("outline"),
    overlay0: h("outline_variant"),
    overlay1: h("outline"),
    overlay2: h("on_surface"),
    blue: h("primary"),
    sapphire: h("primary_fixed_dim"),
    cyan: $t_cyan,
    teal: h("secondary"),
    green: $t_green,
    yellow: $t_yellow,
    peach: h("tertiary_fixed_dim"),
    maroon: h("error"),
    red: $t_red,
    mauve: $t_magenta,
    pink: h("tertiary_fixed"),
    lavender: h("primary"),
    primary: h("primary"),
    secondary: h("secondary"),
    tertiary: h("tertiary"),
    error: h("error"),
    on_primary: h("on_primary"),
    on_secondary: h("on_secondary"),
    on_tertiary: h("on_tertiary"),
    on_error: h("on_error"),
    gtk_window_bg: h("surface"),
    gtk_view_bg: h("surface_container"),
    gtk_card_bg: h("surface_container_high"),
    gtk_popover_bg: h("surface_container_high"),
    gtk_accent: h("primary"),
    gtk_accent_container: h("primary_container"),
    gtk_border: h("outline"),
    qt_window: h("surface"),
    qt_base: h("surface_container_lowest"),
    qt_button: h("surface_container"),
    qt_highlight: h("primary_container"),
    qt_highlight_text: h("on_primary_container"),
    browser_chrome_bg: h("surface"),
    browser_surface: h("surface_container"),
    browser_surface_raised: h("surface_container_high"),
    browser_surface_active: h("surface_container_highest"),
    browser_accent: h("primary"),
    browser_accent_container: h("primary_container"),
    browser_text: h("on_surface"),
    browser_muted: h("on_surface_variant"),
    browser_border: h("outline_variant"),
    browser_link: $t_blue,
    browser_link_visited: h("tertiary"),
    niri_active_border: h("primary"),
    niri_inactive_border: h("outline"),
    xournal_canvas: h("surface_container_lowest"),
    xournal_grid: h("outline_variant"),
    xournal_selection: h("primary")
  }' > "$tmpdir/palette.json"

atomic_install "$tmpdir/palette.json" "$theme_root/palette.$variant.json"
atomic_install "$tmpdir/palette.json" "$theme_root/palette.json"
