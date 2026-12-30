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

    python3 - "$out" <<'PY'
import sys
from pathlib import Path

root = Path(sys.argv[1])

def replace_exact(rel: str, old: str, new: str) -> None:
    p = root / rel
    text = p.read_text()
    assert old in text, f"Expected snippet not found in {rel}: {old!r}"
    p.write_text(text.replace(old, new, 1))

# switchwall.sh: guard venv activation and support Niri outputs.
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

replace_exact("scripts/colors/switchwall.sh", old_venv, new_venv)
replace_exact(
    "scripts/colors/switchwall.sh",
    '    max_width_desired="$(hyprctl monitors -j | jq \'([.[].width] | min)\' | xargs)"\n'
    '    max_height_desired="$(hyprctl monitors -j | jq \'([.[].height] | min)\' | xargs)"',
    '    max_width_desired="$( (hyprctl monitors -j 2>/dev/null | jq \'([.[].width] | min)\' || niri msg -j outputs 2>/dev/null | jq \'[.[] | .logical.width] | min\' || echo 1920) | xargs )"\n'
    '    max_height_desired="$( (hyprctl monitors -j 2>/dev/null | jq \'([.[].height] | min)\' || niri msg -j outputs 2>/dev/null | jq \'[.[] | .logical.height] | min\' || echo 1080) | xargs )"',
)

# Preserve user profile avatar across preset changes.
replace_exact(
    "scripts/presets.sh",
    "  | del(.profile.onlinePresets, .profile.uploadGuideSeen)",
    "  | del(.profile.onlinePresets, .profile.uploadGuideSeen, .profile.avatarPath, .profile.avatarPicture)",
)

# Replace hardcoded dolphin / kitty / fish references in QMLs.
replace_exact("modules/ii/bar/AvatarPopup.qml", '["dolphin",', '["nautilus",')
replace_exact("modules/ii/settings/pages/Profile.qml", '["dolphin",', '["nautilus",')
replace_exact(
    "modules/ii/bar/UpdatesCount.qml",
    'command: ["kitty", "--hold", "end4-update"]',
    'command: ["wezterm", "start", "--always-new-process", "--", "end4-update"]',
)
replace_exact(
    "services/DotsUpdater.qml",
    '"kitty", "--hold", "end4-update"',
    '"wezterm", "start", "--always-new-process", "--", "end4-update"',
)
replace_exact(
    "services/LauncherSearch.qml",
    "fish -C '",
    "start --always-new-process -- zsh -c '",
)

# Update Config.qml defaults for Livara / Niri.
replace_exact("modules/common/Config.qml", "property bool onlinePresets: false", "property bool onlinePresets: true")
replace_exact(
    "modules/common/Config.qml",
    'property string changePassword: "kitty -1 --hold=yes fish -i -c \'passwd\'"',
    'property string changePassword: "wezterm start --always-new-process -- passwd"',
)
replace_exact(
    "modules/common/Config.qml",
    'property string terminal: "kitty -1"',
    'property string terminal: "wezterm"',
)
replace_exact(
    "modules/common/Config.qml",
    'property string update: "kitty --hold end4-update"',
    'property string update: "wezterm start --always-new-process -- end4-update"',
)
replace_exact(
    "modules/common/Config.qml",
    'property string volumeMixer: `~/.config/hypr/hyprland/scripts/launch_first_available.sh "pavucontrol-qt" "pavucontrol"`',
    'property string volumeMixer: "pavucontrol"',
)
replace_exact(
    "modules/common/Config.qml",
    '"org.kde.dolphin", "kitty",]',
    '"org.gnome.Nautilus", "wezterm",]',
)
replace_exact(
    "modules/common/Config.qml",
    '[ "org.kde.dolphin", "kitty", "cmake-gui"]',
    '[ "org.gnome.Nautilus", "wezterm", "cmake-gui"]',
)

# Expose Presets (Profile.qml) directly in the default Settings sidebar.
settings_pages_files = list(root.rglob("SettingsPages.qml"))
assert len(settings_pages_files) == 1, f"Expected 1 SettingsPages.qml, got {settings_pages_files}"
sp_path = settings_pages_files[0]
sp_text = sp_path.read_text()
old_services = '            { id: "services",  name: Translation.tr("Services"),  icon: "settings",       file: "ServicesConfig.qml" },'
new_services = (
    old_services
    + '\n            { id: "presets",   name: Translation.tr("Presets"),   icon: "hallway",        file: "Profile.qml" },'
)
assert old_services in sp_text, "services entry not found in SettingsPages.qml"
sp_path.write_text(sp_text.replace(old_services, new_services, 1))
PY
  '';
}
