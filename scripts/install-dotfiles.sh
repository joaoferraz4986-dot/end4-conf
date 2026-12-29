#!/usr/bin/env bash
set -euo pipefail

PC="$1"
shift || true

FORCE=0
if [[ "${1:-}" == "--force" ]]; then
  FORCE=1
fi

CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
STATE="${XDG_STATE_HOME:-$HOME/.local/state}"
TARGET="$CONFIG/quickshell/end4-pC"

mkdir -p "$CONFIG/quickshell" "$CONFIG/illogical-impulse" "$STATE/quickshell/user/generated"

if [[ -e "$TARGET" || -L "$TARGET" ]]; then
  if [[ "$FORCE" -eq 1 ]]; then
    rm -rf "$TARGET"
  else
    echo "[KEEP] $TARGET"
    exit 0
  fi
fi

if [[ ! -e "$PC" ]]; then
  echo "[ERROR] Missing source: $PC" >&2
  exit 1
fi

cp -aT --no-preserve=ownership "$PC" "$TARGET"
find "$TARGET" \( -type f -o -type d \) -exec chmod u+w {} +
echo "[INSTALLED] $TARGET"
