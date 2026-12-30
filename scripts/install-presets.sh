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

SEEN_FILE="$TMPDIR_ROOT/seen_names.txt"
: > "$SEEN_FILE"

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
    echo "[WARN] Failed to fetch tree from $repo via curl" >&2
    if command -v gh >/dev/null 2>&1; then
      echo "[INFO] Retrying $repo via gh api..."
      if ! gh api "repos/$repo/git/trees/$branch?recursive=1" > "$tree_json"; then
        echo "[WARN] Failed to fetch tree from $repo" >&2
        return 0
      fi
    else
      return 0
    fi
  fi

  python3 - "$repo" "$branch" "$tree_json" "$TMPDIR_ROOT" "$LOCAL_PRESETS_DIR" "$PRESET_INSTALL_PY" "$MODE" "$FORCE" "$SEEN_FILE" "${wanted[@]}" <<'PY'
import concurrent.futures
import json
import re
import subprocess
import sys
import urllib.parse
import urllib.request
from pathlib import Path

repo, branch, tree_path, tmp_root, local_dir, install_py, mode, force_s, seen_path = sys.argv[1:10]
force = force_s == "1"
wanted = set(sys.argv[10:])

MEDIA_RE = re.compile(r"\.(png|jpe?g|webp|mp4|webm|mkv)$", re.IGNORECASE)

data = json.loads(Path(tree_path).read_text(encoding="utf-8"))
tree = data.get("tree", [])

repo_files_by_basename: dict[str, str] = {}
groups: dict[str, dict] = {}
for entry in tree:
    if entry.get("type") != "blob":
        continue
    path = entry.get("path", "")
    filename = path.rsplit("/", 1)[-1]
    if MEDIA_RE.search(filename):
        # Prefer shallower paths (e.g. repo root) when resolving fallback assets.
        prev = repo_files_by_basename.get(filename)
        if prev is None or path.count("/") < prev.count("/"):
            repo_files_by_basename[filename] = path
    if not path.startswith("presets/"):
        continue
    parts = path.split("/")
    if len(parts) < 3:
        continue
    folder = parts[1]
    rel = "/".join(parts[2:])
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
    except Exception:
        return False

def collect_media_basenames(node, out: set[str], trail: list[str]) -> None:
    if isinstance(node, dict):
        for k, v in node.items():
            collect_media_basenames(v, out, trail + [k])
    elif isinstance(node, list):
        for v in node:
            collect_media_basenames(v, out, trail)
    elif isinstance(node, str):
        if trail and trail[-1] == "tree" and "collage" in trail:
            try:
                inner = json.loads(node)
                collect_media_basenames(inner, out, trail)
                return
            except ValueError:
                return
        base = node.removeprefix("file://").rsplit("/", 1)[-1]
        if base and MEDIA_RE.search(base):
            out.add(base)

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

def collage_has_existing_image(tree_str: str) -> bool:
    if not tree_str:
        return False
    try:
        root_node = json.loads(tree_str)
    except ValueError:
        return False

    def walk_tree(n) -> bool:
        if isinstance(n, dict):
            img = n.get("img")
            if isinstance(img, str) and img:
                p = Path(img.removeprefix("file://"))
                if p.is_file() and p.stat().st_size > 0:
                    return True
            for v in n.values():
                if walk_tree(v):
                    return True
        elif isinstance(n, list):
            for v in n:
                if walk_tree(v):
                    return True
        return False

    return walk_tree(root_node)

def has_real_background(preset: dict) -> bool:
    bg = preset.get("background") or {}
    wp = bg.get("wallpaperPath") or ""
    if isinstance(wp, str) and wp:
        p = Path(wp.removeprefix("file://"))
        if p.is_file() and p.stat().st_size > 0:
            return True
    collage = bg.get("collage") or {}
    if collage.get("enable") is True and collage_has_existing_image(collage.get("tree") or ""):
        return True
    return False

def raw_url_for(repo_path: str) -> str:
    encoded = "/".join(urllib.parse.quote(seg) for seg in repo_path.split("/"))
    return f"https://raw.githubusercontent.com/{repo}/{branch}/{encoded}"

seen_file = Path(seen_path)
seen_names = set(seen_file.read_text(encoding="utf-8").splitlines()) if seen_file.exists() else set()

installed = 0
skipped_no_bg = 0
failed = 0

for folder in sorted(groups):
    if mode != "all" and folder not in wanted:
        continue
    g = groups[folder]
    if not g["json"]:
        continue

    safe = safe_name(folder)
    out_file = Path(local_dir) / f"{safe}.json"
    if out_file.exists():
        if force and safe not in seen_names:
            out_file.unlink()
        elif not force:
            print(f"[KEEP] {repo}/{folder} -> {out_file.name}")
            seen_names.add(safe)
            continue

    asset_dir = Path(tmp_root) / "assets" / safe_name(repo) / safe
    asset_dir.mkdir(parents=True, exist_ok=True)
    json_repo_path, json_filename = g["json"]
    json_path = asset_dir / json_filename

    if not download(raw_url_for(json_repo_path), json_path):
        print(f"[SKIP] {repo}/{folder} (json download failed)", file=sys.stderr)
        failed += 1
        continue

    try:
        preset_data = json.loads(json_path.read_text(encoding="utf-8"))
    except ValueError:
        print(f"[SKIP] {repo}/{folder} (invalid json)", file=sys.stderr)
        failed += 1
        continue

    # Queue all assets inside presets/<folder>/ plus any referenced media found elsewhere in repo.
    download_map: dict[str, str] = {}
    for file_path, file_name in g["files"]:
        if file_path != json_repo_path:
            download_map[file_name] = file_path

    referenced: set[str] = set()
    collect_media_basenames(preset_data, referenced, [])
    for base in referenced:
        if base not in download_map and base in repo_files_by_basename:
            download_map[base] = repo_files_by_basename[base]

    downloaded_assets: set[str] = set()
    if download_map:
        with concurrent.futures.ThreadPoolExecutor(max_workers=6) as pool:
            futs = {
                pool.submit(download, raw_url_for(rp), asset_dir / fn): fn
                for fn, rp in download_map.items()
            }
            for fut in concurrent.futures.as_completed(futs):
                fn = futs[fut]
                if fut.result():
                    downloaded_assets.add(fn)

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
    if res.returncode != 0:
        print(f"[FAIL] {repo}/{folder}: {res.stderr.strip()}", file=sys.stderr)
        failed += 1
        continue

    lines = res.stdout.strip().splitlines()
    out_path = Path(lines[0]) if lines else out_file
    if out_path.is_file():
        final_data = json.loads(out_path.read_text(encoding="utf-8"))
        if not has_real_background(final_data):
            out_path.unlink()
            print(f"[SKIP-NO-BG] {repo}/{folder}")
            skipped_no_bg += 1
            continue
        seen_names.add(out_path.stem)
        installed += 1
        print(f"[INSTALLED] {repo}/{folder} -> {out_path.name}")
    else:
        failed += 1

seen_file.write_text("\n".join(sorted(seen_names)) + ("\n" if seen_names else ""), encoding="utf-8")
print(f"[SUMMARY] {repo}: installed={installed} skipped_no_bg={skipped_no_bg} failed={failed}")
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
