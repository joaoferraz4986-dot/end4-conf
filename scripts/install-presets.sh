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
FORCE=0
REQUESTED=()
for arg in "$@"; do
  if [[ "$arg" == "--all" ]]; then
    MODE="all"
  elif [[ "$arg" == "--force" ]]; then
    FORCE=1
  elif [[ "$arg" == "--help" || "$arg" == "-h" ]]; then
    echo "Usage: end4-install-presets [--force] [--all | preset1 preset2 ...]"
    exit 0
  else
    MODE="custom"
    REQUESTED+=("$arg")
  fi
done

CURATED_PCTRADE=(
  Alita
  Astronaut
  Asuka_V2
  Better_Glass
  Caelestia-Evangelion
  Cosmonote_Lucy
  Emerald_Emilia_v3
  Glassy_2
  Hu_Tao
  Liquid_Glass_Minimal
  M3_Zero
  Minimal_For_Laptops
  Persona_3_Reload
  Samurai_Pink
  The_Dark_Knight
  Void_Style_V2
  Catppuccin
  Tokyo_Night
)

CURATED_BLAPPLES=(
  frieren
  glassy
  samurai
  catalina
  minimal-dark
  reze
  raiden_shogun
  porsche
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

  python3 - "$repo" "$branch" "$tree_json" "$TMPDIR_ROOT" "$LOCAL_PRESETS_DIR" "$PRESET_INSTALL_PY" "$MODE" "$FORCE" "${wanted[@]}" <<'PY'
import json
import re
import subprocess
import sys
import urllib.parse
import urllib.request
from pathlib import Path

repo, branch, tree_path, tmp_root, local_dir, install_py, mode, force_s = sys.argv[1:9]
force = force_s == "1"
wanted = set(sys.argv[9:])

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

def rewrite_paths(node, asset_dir: Path, downloaded: set[str], trail: list[str]):
    if isinstance(node, dict):
        return {k: rewrite_paths(v, asset_dir, downloaded, trail + [k]) for k, v in node.items()}
    if isinstance(node, list):
        return [rewrite_paths(v, asset_dir, downloaded, trail) for v in node]
    if isinstance(node, str):
        if trail and trail[-1] == "tree" and "collage" in trail:
            try:
                inner = json.loads(node)
                return json.dumps(rewrite_paths(inner, asset_dir, downloaded, trail), separators=(",", ":"))
            except ValueError:
                return node
        raw = node.removeprefix("file://")
        base = raw.rsplit("/", 1)[-1]
        if base in downloaded:
            return str(asset_dir / base)
        return node
    return node

for folder in sorted(groups):
    if mode != "all" and folder not in wanted:
        continue
    g = groups[folder]
    if not g["json"]:
        continue
    out_file = Path(local_dir) / f"{safe_name(folder)}.json"
    if out_file.exists():
        if force:
            out_file.unlink()
        else:
            print(f"[KEEP] {repo}/{folder} -> {out_file.name}")
            continue

    asset_dir = Path(tmp_root) / "assets" / safe_name(repo) / safe_name(folder)
    asset_dir.mkdir(parents=True, exist_ok=True)
    json_repo_path, json_filename = g["json"]

    downloaded_assets: set[str] = set()
    ok_json = False
    for file_path, file_name in g["files"]:
        encoded = "/".join(urllib.parse.quote(seg) for seg in file_path.split("/"))
        raw_url = f"https://raw.githubusercontent.com/{repo}/{branch}/{encoded}"
        dest = asset_dir / file_name
        if download(raw_url, dest):
            if file_path == json_repo_path:
                ok_json = True
            else:
                downloaded_assets.add(file_name)
        elif file_path == json_repo_path:
            ok_json = False
            break

    if not ok_json:
        print(f"[SKIP] {repo}/{folder} (json download failed)", file=sys.stderr)
        continue

    # Rewrite asset filenames/foreign paths to point to asset_dir (matches PresetsOnline.qml)
    # so preset_install.py copies wallpapers/avatars/assets into ~/Pictures/.
    json_path = asset_dir / json_filename
    preset_data = json.loads(json_path.read_text(encoding="utf-8"))
    preset_data = rewrite_paths(preset_data, asset_dir, downloaded_assets, [])
    if isinstance(preset_data.get("profile"), dict) and downloaded_assets:
        preset_data["profile"]["avatarPath"] = str(asset_dir)
    json_path.write_text(json.dumps(preset_data, indent=2, ensure_ascii=False), encoding="utf-8")

    res = subprocess.run(
        [
            sys.executable,
            install_py,
            str(json_path),
            str(asset_dir),
            local_dir,
            f"{repo}/presets/{folder}",
            folder,
        ],
        capture_output=True,
        text=True,
    )
    if res.returncode == 0:
        lines = res.stdout.strip().splitlines()
        first_line = lines[0] if lines else ""
        extra = f" ({lines[1]})" if len(lines) > 1 else ""
        print(f"[INSTALLED] {repo}/{folder} -> {first_line}{extra}")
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
