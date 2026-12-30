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

# Super+Space launcher fixes for Niri (keyboard focus, click-outside close, disable Hyprland overview grid).
replace_exact(
    "modules/ii/overview/Overview.qml",
    "        WlrLayershell.keyboardFocus: GlobalStates.overviewOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None",
    '        WlrLayershell.keyboardFocus: GlobalStates.overviewOpen ? (WM.compositor === "hyprland" ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive) : WlrKeyboardFocus.None',
)
replace_exact(
    "modules/ii/overview/Overview.qml",
    "            item: GlobalStates.overviewOpen ? (panelWindow.windowDragging ? fullscreenMask : columnMask) : null",
    '            item: GlobalStates.overviewOpen ? ((panelWindow.windowDragging || WM.compositor !== "hyprland") ? fullscreenMask : columnMask) : null',
)
replace_exact(
    "modules/ii/overview/Overview.qml",
    "                    GlobalFocusGrab.addDismissable(panelWindow);\n"
    "                }\n"
    "            }",
    "                    GlobalFocusGrab.addDismissable(panelWindow);\n"
    "                    Qt.callLater(() => searchWidget.focusSearchInput());\n"
    "                }\n"
    "            }",
)
replace_exact(
    "modules/ii/overview/Overview.qml",
    "        Item {\n"
    "            id: fullscreenMask\n"
    "            anchors.fill: parent\n"
    "        }",
    "        Item {\n"
    "            id: fullscreenMask\n"
    "            anchors.fill: parent\n"
    "        }\n\n"
    "        MouseArea {\n"
    "            anchors.fill: parent\n"
    '            visible: GlobalStates.overviewOpen && WM.compositor !== "hyprland"\n'
    "            onPressed: GlobalStates.overviewOpen = false\n"
    "        }",
)
replace_exact(
    "modules/ii/overview/Overview.qml",
    "                } else if (event.key === Qt.Key_Left) {\n"
    "                    if (!panelWindow.searchingText)\n"
    '                        Hyprland.dispatch("workspace r-1");\n'
    "                } else if (event.key === Qt.Key_Right) {\n"
    "                    if (!panelWindow.searchingText)\n"
    '                        Hyprland.dispatch("workspace r+1");\n'
    "                }",
    "                } else if (event.key === Qt.Key_Left) {\n"
    "                    if (!panelWindow.searchingText)\n"
    '                        WM.switchWorkspaceRelative("prev");\n'
    "                } else if (event.key === Qt.Key_Right) {\n"
    "                    if (!panelWindow.searchingText)\n"
    '                        WM.switchWorkspaceRelative("next");\n'
    "                }",
)
replace_exact(
    "modules/ii/overview/Overview.qml",
    "                active: GlobalStates.overviewOpen && (Config?.options.overview.enable ?? true)",
    '                active: WM.compositor === "hyprland" && GlobalStates.overviewOpen && (Config?.options.overview.enable ?? true)',
)
replace_exact(
    "modules/ii/overview/SearchWidget.qml",
    "                maskSource: Rectangle {\n"
    "                    width: searchWidgetContent.width\n"
    "                    height: searchWidgetContent.width\n"
    "                    radius: searchWidgetContent.radius\n"
    "                }",
    "                maskSource: Rectangle {\n"
    "                    width: searchWidgetContent.width\n"
    "                    height: searchWidgetContent.height\n"
    "                    radius: searchWidgetContent.radius\n"
    "                }",
)
replace_exact(
    "services/LauncherSearch.qml",
    '                Hyprland.dispatch(`hl.dsp.global("quickshell:wallpaperSelectorToggle")`)',
    "                GlobalStates.wallpaperSelectorOpen = !GlobalStates.wallpaperSelectorOpen",
)

# Battery pill font family & sizing fixes.
replace_exact(
    "modules/common/widgets/ClippedProgressBar.qml",
    "    font {\n"
    "        pixelSize: 13\n"
    "        weight: text.length > 2 ? Font.Medium : Font.DemiBold\n"
    "    }",
    "    font {\n"
    "        family: Appearance.font.family.numbers\n"
    "        pixelSize: text.length > 2 ? 10 : 11\n"
    "        weight: text.length > 2 ? Font.Medium : Font.DemiBold\n"
    "    }",
)
replace_exact(
    "modules/ii/bar/BatteryGlyph.qml",
    "        Item {\n"
    "            implicitWidth: root.vertical ? batteryProgress.valueBarHeight + 8 : batteryProgress.valueBarWidth\n"
    "            implicitHeight: root.vertical ? batteryProgress.valueBarWidth : batteryProgress.valueBarHeight\n\n"
    "            ClippedProgressBar {\n"
    "                id: batteryProgress\n"
    "                anchors.centerIn: parent\n"
    "                value: root.percentage\n"
    "                text: root.numberText\n"
    "                rotation: root.vertical ? -90 : 0\n"
    "                highlightColor: root.accentColor\n\n"
    "                Item {\n"
    "                    anchors.centerIn: parent\n"
    "                    width: batteryProgress.valueBarWidth\n"
    "                    height: batteryProgress.valueBarHeight",
    "        Item {\n"
    "            implicitWidth: root.vertical ? batteryProgress.implicitHeight + 8 : batteryProgress.implicitWidth\n"
    "            implicitHeight: root.vertical ? batteryProgress.implicitWidth : batteryProgress.implicitHeight\n\n"
    "            ClippedProgressBar {\n"
    "                id: batteryProgress\n"
    "                anchors.centerIn: parent\n"
    "                valueBarWidth: root.showBolt ? 36 : (root.percentValue > 99 ? 34 : 30)\n"
    "                value: root.percentage\n"
    "                text: root.numberText\n"
    "                rotation: root.vertical ? -90 : 0\n"
    "                highlightColor: root.accentColor\n\n"
    "                Item {\n"
    "                    visible: false\n"
    "                    width: batteryProgress.implicitWidth\n"
    "                    height: batteryProgress.implicitHeight\n\n"
    "                    Item {\n"
    "                        x: 0\n"
    "                        y: 0\n"
    "                        width: batteryProgress.valueBarWidth\n"
    "                        height: batteryProgress.valueBarHeight",
)
replace_exact(
    "modules/ii/bar/BatteryGlyph.qml",
    "                                visible: root.percentage < 1 && root.showPercentage\n"
    "                            }\n"
    "                        }\n"
    "                    }\n"
    "                }\n"
    "            }\n"
    "        }",
    "                                visible: root.percentage < 1 && root.showPercentage\n"
    "                            }\n"
    "                        }\n"
    "                    }\n"
    "                    }\n"
    "                }\n"
    "            }\n"
    "        }",
)
replace_exact(
    "modules/ii/bar/BatteryGlyph.qml",
    "                            MaterialSymbol {\n"
    "                                Layout.alignment: Qt.AlignVCenter\n"
    "                                Layout.topMargin: 2\n"
    "                                Layout.leftMargin: -2\n"
    "                                Layout.rightMargin: -2\n"
    "                                fill: 1\n"
    '                                text: "bolt"\n'
    "                                iconSize: Appearance.font.pixelSize.smaller\n"
    "                                visible: root.showBolt\n"
    "                            }\n"
    "                            StyledText {\n"
    "                                Layout.alignment: Qt.AlignVCenter\n"
    "                                Layout.topMargin: 2\n"
    "                                font: batteryProgress.font\n"
    "                                text: root.numberText\n"
    "                            }",
    "                            MaterialSymbol {\n"
    "                                Layout.alignment: Qt.AlignVCenter\n"
    "                                Layout.topMargin: 0\n"
    "                                Layout.leftMargin: -2\n"
    "                                Layout.rightMargin: -2\n"
    "                                fill: 1\n"
    '                                text: "bolt"\n'
    "                                iconSize: Appearance.font.pixelSize.smaller\n"
    "                                visible: root.showBolt\n"
    "                            }\n"
    "                            StyledText {\n"
    "                                Layout.alignment: Qt.AlignVCenter\n"
    "                                Layout.topMargin: 0\n"
    "                                font: batteryProgress.font\n"
    "                                text: root.numberText\n"
    "                            }",
)

# Bar left spacing (hide empty leftSidebarButton group when disabled), NixOS XKB path, and Workspaces bool warnings.
for bar_rel in ("modules/ii/bar/BarContent.qml", "modules/ii/verticalBar/VerticalBarContent.qml"):
    replace_exact(
        bar_rel,
        "    function filterLayout(layout) {\n"
        "        if (trayHasItems) return layout\n"
        '        return layout.filter(name => name !== "sysTray")\n'
        "    }",
        "    readonly property bool leftSidebarEnabled: (Config.options.policies.ai !== 0)\n"
        "        || Config.options.sidebar.translator.enable\n"
        "        || (Config.options.policies.weeb !== 0)\n\n"
        "    function filterLayout(layout) {\n"
        "        return layout.filter(name => {\n"
        '            if (name === "sysTray" && !trayHasItems) return false\n'
        '            if (name === "leftSidebarButton" && !leftSidebarEnabled) return false\n'
        "            return true\n"
        "        })\n"
        "    }",
    )

replace_exact(
    "services/NiriXkb.qml",
    '    property var baseLayoutFilePath: "/usr/share/X11/xkb/rules/base.lst"',
    '    property var baseLayoutFilePath: "/etc/end4/xkb/rules/base.lst"',
)

replace_exact(
    "modules/ii/bar/Workspaces.qml",
    "                    property bool currentOccupied: wsModel.occupied[index] && wsId != wsModel.fakeWorkspace\n"
    "                    property bool previousOccupied: index > 0 && wsModel.occupied[index - 1] && (wsId - 1) != wsModel.fakeWorkspace\n"
    "                    property bool nextOccupied: index < wsModel.shownCount - 1 && wsModel.occupied[index + 1] && (wsId + 1) != wsModel.fakeWorkspace",
    "                    property bool currentOccupied: Boolean(wsModel.occupied[index]) && wsId != wsModel.fakeWorkspace\n"
    "                    property bool previousOccupied: index > 0 && Boolean(wsModel.occupied[index - 1]) && (wsId - 1) != wsModel.fakeWorkspace\n"
    "                    property bool nextOccupied: index < wsModel.shownCount - 1 && Boolean(wsModel.occupied[index + 1]) && (wsId + 1) != wsModel.fakeWorkspace",
)
PY
  '';
}
