{ pkgs, end4-pc-src }:

let
  patched = pkgs.applyPatches {
    name = "end4-pc-patched";
    src = end4-pc-src.outPath;
    patches = [
      ../patches/end4-pc-nixos.patch
      ../patches/end4-pc-updater.patch
      ../patches/end4-pc-updates.patch
      ../patches/end4-pc-runtime.patch
    ];
  };
in
{
  end4-pc = pkgs.runCommand "end4-pc-niri" {
    nativeBuildInputs = [ pkgs.python3 ];
  } ''
    cp -a ${patched} "$out"
    chmod -R u+w "$out"

    for f in \
      "$out/scripts/colors/switchwall.sh" \
      "$out/scripts/colors/applycolor.sh" \
      "$out/scripts/kvantum/materialQT.sh" \
      "$out/scripts/colors/random/random_konachan_wall.sh" \
      "$out/scripts/colors/random/random_osu_wall.sh"; do
      if [ -f "$f" ]; then
        sed -i 's/QUICKSHELL_CONFIG_NAME="ii"/QUICKSHELL_CONFIG_NAME="end4-pC"/g' "$f"
      fi
    done

    python3 - "$out/scripts/colors/switchwall.sh" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
text = path.read_text()

old_venv = """    source "$(eval echo $ILLOGICAL_IMPULSE_VIRTUAL_ENV)/bin/activate"

    if [[ -n "$colors_lock_flag" ]]; then
        output_scss="$STATE_DIR/user/generated/material_colors_lock.scss"
    else
        output_scss="$STATE_DIR/user/generated/material_colors.scss"
    fi

    python3 "$SCRIPT_DIR/generate_colors_material.py" "''${generate_colors_material_args[@]}" \\
        > "$output_scss"
    deactivate

    if [[ -z "$colors_lock_flag" ]]; then
        "$SCRIPT_DIR"/applycolor.sh
        update_icon_scheme "$mode_flag"
    fi"""

new_venv = """    venv_dir="$(eval echo "$ILLOGICAL_IMPULSE_VIRTUAL_ENV")"
    if [[ -f "$venv_dir/bin/activate" ]]; then
        source "$venv_dir/bin/activate"

        if [[ -n "$colors_lock_flag" ]]; then
            output_scss="$STATE_DIR/user/generated/material_colors_lock.scss"
        else
            output_scss="$STATE_DIR/user/generated/material_colors.scss"
        fi

        python3 "$SCRIPT_DIR/generate_colors_material.py" "''${generate_colors_material_args[@]}" \\
            > "$output_scss"
        deactivate

        if [[ -z "$colors_lock_flag" ]]; then
            "$SCRIPT_DIR"/applycolor.sh
            update_icon_scheme "$mode_flag"
        fi
    elif [[ -z "$colors_lock_flag" ]]; then
        update_icon_scheme "$mode_flag" || true
    fi"""

assert old_venv in text, "venv block not found in switchwall.sh"
text = text.replace(old_venv, new_venv, 1)

old_dims = """    max_width_desired="$(hyprctl monitors -j | jq '([.[].width] | min)' | xargs)"
    max_height_desired="$(hyprctl monitors -j | jq '([.[].height] | min)' | xargs)" """.rstrip()

new_dims = """    max_width_desired="$( (hyprctl monitors -j 2>/dev/null | jq '([.[].width] | min)' || niri msg -j outputs 2>/dev/null | jq '[.[] | .logical.width] | min' || echo 1920) | xargs )"
    max_height_desired="$( (hyprctl monitors -j 2>/dev/null | jq '([.[].height] | min)' || niri msg -j outputs 2>/dev/null | jq '[.[] | .logical.height] | min' || echo 1080) | xargs )" """.rstrip()

assert old_dims in text, "hyprctl monitor dims block not found in switchwall.sh"
text = text.replace(old_dims, new_dims, 1)

path.write_text(text)
PY
  '';
}
