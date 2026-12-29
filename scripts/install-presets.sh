#!/usr/bin/env bash
set -euo pipefail

CONFIG="${XDG_CONFIG_HOME:-$HOME/.config}"
LOCAL_PRESETS_DIR="$CONFIG/illogical-impulse/presets"
PRESET_INSTALL_PY="$CONFIG/quickshell/end4-pC/scripts/preset_install.py"

if [[ ! -f "$PRESET_INSTALL_PY" ]]; then
  echo "[ERROR] Missing $PRESET_INSTALL_PY — run end4-install first." >&2
  exit 1
fi

mkdir -p "$LOCAL_PRESETS_DIR"

MODE="curated"
REQUESTED=()
for arg in "$@"; do
  if [[ "$arg" == "--all" ]]; then
    MODE="all"
  elif [[ "$arg" == "--help" || "$arg" == "-h" ]]; then
    echo "Usage: end4-install-presets [--all | preset1 preset2 ...]"
    exit 0
  else
    MODE="custom"
    REQUESTED+=("$arg")
  fi
done

CURATED_PCTRADE=(
  End4_default
  Minimal_For_Laptops
  Better_Glass
  Liquid_Glass_Minimal
  Glassy_2
  M3_Zero
  Simple
  shadcn
  Catppuccin
  Tokyo_Night
  Nord
  Gruvbox
  Dracula
  Everforest
  Rosepine
  OneDark
)

CURATED_BLAPPLES=(
  minimal-dark
  minimal-light
  glassy
  samurai
  catalina
)

TMPDIR_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMPDIR_ROOT"' EXIT

fetch_and_install_from_repo() {
  local repo="$1"
  local branch="$2"
  shift 2
  local -a wanted=("$@")

  local tree_json="$TMPDIR_ROOT/${repo//\//_}.json"
  echo "[INFO] Fetching preset index from $repo..."
  if ! curl -fsSL \
    -H "Accept: application/vnd.github+json" \
    -H "User-Agent: end4-conf-installer" \
    "https://api.github.com/repos/$repo/git/trees/$branch?recursive=1" \
    -o "$tree_json"; then
    echo "[WARN] Failed to fetch tree from $repo" >&2
    return 0
  fi

  python3 - "$repo" "$branch" "$tree_json" "$TMPDIR_ROOT" "$LOCAL_PRESETS_DIR" "$PRESET_INSTALL_PY" "$MODE" "${wanted[@]}" <<'PY'
import json
import re
import subprocess
import sys
import urllib.parse
import urllib.request
from pathlib import Path

repo, branch, tree_path, tmp_root, local_dir, install_py, mode = sys.argv[1:8]
wanted = set(sys.argv[8:])

data = json.loads(Path(tree_path).read_text(encoding="utf-8"))
tree = data.get("tree", [])

groups: dict[str, dict] = {}
for entry in tree:
    if entry.get("type") != "blob":
        continue
    path = entry.get("path", "")
    if not path.startswith("presets/"):
        continue
    parts = path.split("/")
    if len(parts) < 3:
        continue
    folder = parts[1]
    rel = "/".join(parts[2:])
    filename = parts[-1]
    g = groups.setdefault(folder, {"json": None, "files": []})
    if rel.lower() == "meta.json" or filename.lower() == "preview.png":
        continue
    if "/" not in rel and filename.lower().endswith(".json") and g["json"] is None:
        g["json"] = (path, filename)
    g["files"].append((path, filename))

def safe_name(name: str) -> str:
    return re.sub(r"[^\w.-]+", "_", name).strip("._") or "preset"

def download(url: str, dest: Path) -> bool:
    dest.parent.mkdir(parents=True, exist_ok=True)
    req = urllib.request.Request(url, headers={"User-Agent": "end4-conf-installer"})
    try:
        with urllib.request.urlopen(req, timeout=30) as resp:
            dest.write_bytes(resp.read())
        return True
    except Exception as exc:
        print(f"  [WARN] failed {url}: {exc}", file=sys.stderr)
        return False

for folder in sorted(groups):
    if mode != "all" and folder not in wanted:
        continue
    g = groups[folder]
    if not g["json"]:
        continue
    out_file = Path(local_dir) / f"{safe_name(folder)}.json"
    if out_file.exists():
        print(f"[KEEP] {repo}/{folder} -> {out_file.name}")
        continue

    asset_dir = Path(tmp_root) / "assets" / safe_name(repo) / safe_name(folder)
    asset_dir.mkdir(parents=True, exist_ok=True)
    json_repo_path, json_filename = g["json"]

    ok_all = True
    for file_path, file_name in g["files"]:
        encoded = "/".join(urllib.parse.quote(seg) for seg in file_path.split("/"))
        raw_url = f"https://raw.githubusercontent.com/{repo}/{branch}/{encoded}"
        if not download(raw_url, asset_dir / file_name):
            if file_path == json_repo_path:
                ok_all = False
                break

    if not ok_all:
        print(f"[SKIP] {repo}/{folder} (json download failed)", file=sys.stderr)
        continue

    res = subprocess.run(
        [
            sys.executable,
            install_py,
            str(asset_dir / json_filename),
            str(asset_dir),
            local_dir,
            f"{repo}/presets/{folder}",
            folder,
        ],
        capture_output=True,
        text=True,
    )
    if res.returncode == 0:
        first_line = (res.stdout.strip().splitlines() or [""])[0]
        print(f"[INSTALLED] {repo}/{folder} -> {first_line}")
    else:
        print(f"[FAIL] {repo}/{folder}: {res.stderr.strip()}", file=sys.stderr)
PY
}

if [[ "$MODE" == "all" ]]; then
  fetch_and_install_from_repo "pctrade/end4-pCpresets" "main"
  fetch_and_install_from_repo "Blapples/wallpapers" "main"
elif [[ "$MODE" == "custom" ]]; then
  fetch_and_install_from_repo "pctrade/end4-pCpresets" "main" "${REQUESTED[@]}"
  fetch_and_install_from_repo "Blapples/wallpapers" "main" "${REQUESTED[@]}"
else
  fetch_and_install_from_repo "pctrade/end4-pCpresets" "main" "${CURATED_PCTRADE[@]}"
  fetch_and_install_from_repo "Blapples/wallpapers" "main" "${CURATED_BLAPPLES[@]}"
fi
