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
    "                    layer.smooth: true\n"
    "                    layer.textureSize: Qt.size(Math.max(1, Math.ceil(width * 2)), Math.max(1, Math.ceil(height * 2)))\n"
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

# Clean preset merge (no stale widgets/bar slots) and proportional scaling for smaller logical screens.
replace_exact(
    "scripts/presets.sh",
    "        # Filter preset input before merge so blacklisted keys never overwrite local config\n"
    "        tmp=$(mktemp)\n"
    '        jq "$BLACKLIST_FILTER" "$preset_file" > "$tmp"\n'
    '        jq -s \'.[0] * .[1] | del(._presetMeta)\' "$CONFIG_FILE" "$tmp" | config_json_replace "$CONFIG_FILE"\n'
    '        rm -f "$tmp"',
    "        # Filter preset input, clear omitted widgets/dynamicIsland slots, and scale coords for current logical screen\n"
    "        tmp=$(mktemp)\n"
    '        jq "$BLACKLIST_FILTER" "$preset_file" > "$tmp"\n'
    "        sw=1920\n"
    "        sh=1080\n"
    '        if dims="$(niri msg -j outputs 2>/dev/null | jq -r \'[.[].logical | "\\(.width) \\(.height)"] | first // empty\' 2>/dev/null)" && [ -n "$dims" ]; then\n'
    "            read -r sw sh <<< \"$dims\"\n"
    '        elif dims="$(hyprctl monitors -j 2>/dev/null | jq -r \'[.[0].width, .[0].height] | "\\(.[0]) \\(.[1])"\' 2>/dev/null)" && [ -n "$dims" ]; then\n'
    "            read -r sw sh <<< \"$dims\"\n"
    "        fi\n"
    "        jq -s --argjson sw \"$sw\" --argjson sh \"$sh\" '\n"
    "          .[0] as $base | .[1] as $preset\n"
    "          | ($preset.background.widgets // {}) as $pw\n"
    "          | ($base | if (.background.widgets | type) == \"object\" then\n"
    "              .background.widgets |= with_entries(\n"
    "                .key as $k\n"
    "                | if (.value | type) == \"object\" and ($pw | has($k) | not)\n"
    "                then .value.enable = false\n"
    "                else . end\n"
    "              )\n"
    "            else . end) as $b1\n"
    "          | ($preset.bar.dynamicIsland // {}) as $pdi\n"
    "          | ($b1 | if (.bar.dynamicIsland | type) == \"object\" then\n"
    "              .bar.dynamicIsland.leftWidget = (if ($pdi | has(\"leftWidget\")) then .bar.dynamicIsland.leftWidget else \"none\" end)\n"
    "              | .bar.dynamicIsland.rightWidget = (if ($pdi | has(\"rightWidget\")) then .bar.dynamicIsland.rightWidget else \"none\" end)\n"
    "              | .bar.dynamicIsland.leftWidgets = (if ($pdi | has(\"leftWidgets\")) then .bar.dynamicIsland.leftWidgets else [] end)\n"
    "              | .bar.dynamicIsland.rightWidgets = (if ($pdi | has(\"rightWidgets\")) then .bar.dynamicIsland.rightWidgets else [] end)\n"
    "            else . end) as $b2\n"
    "          | ($b2 | if ($preset.bar | type) == \"object\" and ($preset.bar | has(\"widgetStyles\") | not)\n"
    "              then .bar.widgetStyles = []\n"
    "              else . end) as $b3\n"
    "          | ($b3 * $preset | del(._presetMeta)) as $merged\n"
    "          | ($merged.background.widgets // {}) as $mw\n"
    "          | ([ $mw | to_entries[] | select((.value | type) == \"object\" and (.value.enable // false) == true) | .value ]\n"
    "             | any(((.x // 0) | type == \"number\" and . > ($sw - 80)) or ((.y // 0) | type == \"number\" and . > ($sh - 80)))) as $needs_scale\n"
    "          | if ($sw < 1920 or $sh < 1080) and $needs_scale then\n"
    "              $merged | .background.widgets |= with_entries(\n"
    "                if (.value | type) == \"object\" then\n"
    "                  .value |= (\n"
    "                    (if (.x | type) == \"number\" then .x = (((.x * $sw / 1920) | round) | if . < 0 then 0 elif . > ($sw - 140) then ($sw - 140) else . end) else . end)\n"
    "                    | (if (.y | type) == \"number\" then .y = (((.y * $sh / 1080) | round) | if . < 0 then 0 elif . > ($sh - 120) then ($sh - 120) else . end) else . end)\n"
    "                  )\n"
    "                else . end\n"
    "              )\n"
    "            else $merged end\n"
    '        \' "$CONFIG_FILE" "$tmp" | config_json_replace "$CONFIG_FILE"\n'
    '        rm -f "$tmp"',
)

# Hide duplicate HyprlandXkbIndicator inside SystemIcons when already added to a bar layout.
replace_exact(
    "modules/ii/bar/SystemIcons.qml",
    "        Loader {\n"
    '            source: "HyprlandXkbIndicator.qml"\n'
    "            onLoaded: item.color = root.iconColor\n"
    "        }",
    "        Loader {\n"
    '            active: !(Config.options.bar.layouts.leftLayout.includes("hyprlandXkbIndicator")\n'
    '                || Config.options.bar.layouts.middleLayout.includes("hyprlandXkbIndicator")\n'
    '                || Config.options.bar.layouts.rightLayout.includes("hyprlandXkbIndicator"))\n'
    "            visible: active\n"
    '            source: "HyprlandXkbIndicator.qml"\n'
    "            onLoaded: item.color = root.iconColor\n"
    "        }",
)

# Fit topbar app icons cleanly inside circles and render offscreen layers/icons sharp at 1.25x scale.
replace_exact(
    "modules/ii/bar/Workspaces.qml",
    "    property real workspaceIconSize: workspaceButtonWidth * 0.69",
    "    property real workspaceIconSize: workspaceButtonWidth * 0.56",
)
replace_exact(
    "modules/ii/bar/Workspaces.qml",
    "                            maskEnabled: true\n"
    "                            maskSource: iconMask\n"
    "                            maskThresholdMin: 0.5\n"
    "                            maskSpreadAtMin: 1",
    "                            maskEnabled: false",
)
replace_exact(
    "modules/ii/bar/Workspaces.qml",
    "            layer.enabled: true\n"
    "            visible: false",
    "            layer.enabled: true\n"
    "            layer.smooth: true\n"
    "            layer.textureSize: Qt.size(Math.max(1, Math.ceil(width * 2)), Math.max(1, Math.ceil(height * 2)))\n"
    "            visible: false",
)
replace_exact(
    "modules/ii/bar/Workspaces.qml",
    "            layer.enabled: true // For the masking",
    "            layer.enabled: true // For the masking\n"
    "            layer.smooth: true\n"
    "            layer.textureSize: Qt.size(Math.max(1, Math.ceil(width * 2)), Math.max(1, Math.ceil(height * 2)))",
)

replace_exact(
    "modules/ii/bar/DocktoPanel.qml",
    "    property real iconSize:      23\n"
    "    property real btnSize:       28",
    "    property real iconSize:      18\n"
    "    property real btnSize:       26",
)
replace_exact(
    "modules/ii/bar/DocktoPanel.qml",
    "                                source: SystemAppearance.iconPath(\n"
    '                                    AppSearch.guessIcon(slotItem.appId), "image-missing")\n'
    "                                implicitSize: root.iconSize",
    "                                source: SystemAppearance.iconPath(\n"
    '                                    AppSearch.guessIcon(slotItem.appId), "image-missing")\n'
    "                                implicitSize: root.iconSize\n"
    "                                mipmap: true",
)
replace_exact(
    "modules/ii/bar/DocktoPanel.qml",
    "                                source: SystemAppearance.iconPath(\n"
    '                                    AppSearch.guessIcon(activeSlot.modelData.appId), "image-missing")\n'
    "                                implicitSize: root.iconSize",
    "                                source: SystemAppearance.iconPath(\n"
    '                                    AppSearch.guessIcon(activeSlot.modelData.appId), "image-missing")\n'
    "                                implicitSize: root.iconSize\n"
    "                                mipmap: true",
)

replace_exact(
    "modules/ii/bar/SysTrayItem.qml",
    "    IconImage {\n"
    "        id: trayIcon\n"
    "        visible: !Config.options.tray.monochromeIcons\n"
    "        source: root.item.icon\n"
    "        anchors.centerIn: parent\n"
    "        width: parent.width\n"
    "        height: parent.height\n"
    "    }",
    "    IconImage {\n"
    "        id: trayIcon\n"
    "        visible: !Config.options.tray.monochromeIcons\n"
    "        source: root.item.icon\n"
    "        anchors.centerIn: parent\n"
    "        implicitSize: 18\n"
    "        mipmap: true\n"
    "    }",
)

replace_exact(
    "modules/common/widgets/CustomIcon.qml",
    "        implicitSize: root.height\n"
    "    }",
    "        implicitSize: root.height\n"
    "        mipmap: true\n"
    "    }",
)

replace_exact(
    "modules/ii/bar/ActiveWindow.qml",
    "        IconImage {\n"
    "            anchors.centerIn: parent\n"
    "            source: root.mainAppIconSource\n"
    "            implicitSize: 18\n"
    '            visible: root.mainAppIconSource !== ""\n'
    "        }",
    "        IconImage {\n"
    "            anchors.centerIn: parent\n"
    "            source: root.mainAppIconSource\n"
    "            implicitSize: 18\n"
    "            mipmap: true\n"
    '            visible: root.mainAppIconSource !== ""\n'
    "        }",
)

replace_exact(
    "modules/ii/bar/Media.qml",
    "                        layer.enabled: true\n"
    "                        layer.effect: OpacityMask {\n"
    "                            maskSource: Rectangle {\n"
    "                                width: artRect.width\n"
    "                                height: artRect.height\n"
    "                                radius: artRect.radius\n"
    "                            }\n"
    "                        }\n\n"
    "                        StyledImage {\n"
    "                            anchors.fill: parent\n"
    "                            source: root.displayedArtFilePath\n"
    "                            fillMode: Image.PreserveAspectCrop\n"
    "                            cache: false\n"
    "                            antialiasing: true\n"
    "                            sourceSize.width: artRect.width\n"
    "                            sourceSize.height: artRect.height\n"
    '                            visible: root.displayedArtFilePath !== ""\n'
    "                        }",
    "                        layer.enabled: true\n"
    "                        layer.smooth: true\n"
    "                        layer.textureSize: Qt.size(Math.max(1, Math.ceil(artRect.width * 2)), Math.max(1, Math.ceil(artRect.height * 2)))\n"
    "                        layer.effect: OpacityMask {\n"
    "                            maskSource: Rectangle {\n"
    "                                width: artRect.width\n"
    "                                height: artRect.height\n"
    "                                radius: artRect.radius\n"
    "                            }\n"
    "                        }\n\n"
    "                        StyledImage {\n"
    "                            anchors.fill: parent\n"
    "                            source: root.displayedArtFilePath\n"
    "                            fillMode: Image.PreserveAspectCrop\n"
    "                            cache: false\n"
    "                            antialiasing: true\n"
    "                            mipmap: true\n"
    "                            sourceSize.width: artRect.width * 2\n"
    "                            sourceSize.height: artRect.height * 2\n"
    '                            visible: root.displayedArtFilePath !== ""\n'
    "                        }",
)

replace_exact(
    "modules/common/widgets/ClippedProgressBar.qml",
    "    contentItem: Item {\n"
    "        id: contentItem\n"
    "        anchors.fill: parent\n"
    "        property alias radius: mainRect.radius\n"
    "        visible: false",
    "    contentItem: Item {\n"
    "        id: contentItem\n"
    "        anchors.fill: parent\n"
    "        property alias radius: mainRect.radius\n"
    "        visible: false\n"
    "        layer.enabled: true\n"
    "        layer.smooth: true\n"
    "        layer.textureSize: Qt.size(Math.max(1, Math.ceil(width * 2)), Math.max(1, Math.ceil(height * 2)))",
)
replace_exact(
    "modules/common/widgets/ClippedProgressBar.qml",
    "    OpacityMask {\n"
    "        id: roundingMask\n"
    "        visible: false\n"
    "        anchors.fill: parent\n"
    "        source: contentItem",
    "    OpacityMask {\n"
    "        id: roundingMask\n"
    "        visible: false\n"
    "        anchors.fill: parent\n"
    "        source: contentItem\n"
    "        layer.enabled: true\n"
    "        layer.smooth: true\n"
    "        layer.textureSize: Qt.size(Math.max(1, Math.ceil(width * 2)), Math.max(1, Math.ceil(height * 2)))",
)

# Restore reactive sizeMode/widgetSize bindings after manual widget resize so preset switches update them cleanly.
replace_exact(
    "modules/ii/background/widgets/calendar/CalendarWidget.qml",
    "            onResizeFinished: {\n"
    "                root.configEntry.sizeMode = root.sizeMode\n"
    "            }",
    "            onResizeFinished: {\n"
    "                root.configEntry.sizeMode = root.sizeMode\n"
    '                root.sizeMode = Qt.binding(() => root.configEntry.sizeMode ?? "2x2")\n'
    "            }",
)
replace_exact(
    "modules/ii/background/widgets/media/MediaWidget.qml",
    "            onResizeFinished: { root.configEntry.sizeMode = root.sizeMode }",
    '            onResizeFinished: { root.configEntry.sizeMode = root.sizeMode; root.sizeMode = Qt.binding(() => root.configEntry.sizeMode ?? "2x3") }',
)
replace_exact(
    "modules/ii/background/widgets/worldclock/WorldClockWidget.qml",
    "                onResizeFinished: { root.configEntry.sizeMode = root.sizeMode }",
    '                onResizeFinished: { root.configEntry.sizeMode = root.sizeMode; root.sizeMode = Qt.binding(() => root.configEntry.sizeMode ?? "2x2") }',
)
replace_exact(
    "modules/ii/background/widgets/usercard/UserCardWidget.qml",
    "            onResizeFinished: {\n"
    "                root.configEntry.sizeMode = root.sizeMode\n"
    "            }",
    "            onResizeFinished: {\n"
    "                root.configEntry.sizeMode = root.sizeMode\n"
    '                root.sizeMode = Qt.binding(() => root.configEntry.sizeMode ?? "2x2")\n'
    "            }",
)
replace_exact(
    "modules/ii/background/widgets/weather/WeatherWidget.qml",
    "            onResizeFinished: { root.configEntry.sizeMode = root.sizeMode }",
    '            onResizeFinished: { root.configEntry.sizeMode = root.sizeMode; root.sizeMode = Qt.binding(() => root.configEntry.sizeMode ?? "1x3") }',
)
replace_exact(
    "modules/ii/background/widgets/images/CustomImage.qml",
    "            onResizeFinished: {\n"
    "                Config.options.background.widgets.customImage.size = root.widgetSize\n"
    "            }",
    "            onResizeFinished: {\n"
    "                Config.options.background.widgets.customImage.size = root.widgetSize\n"
    "                root.widgetSize = Qt.binding(() => Config.options.background.widgets.customImage.size)\n"
    "            }",
)
replace_exact(
    "modules/ii/background/widgets/images/StickerWidget.qml",
    "            onResizeFinished: {\n"
    "                Config.options.background.widgets.sticker.size = root.widgetSize\n"
    "            }",
    "            onResizeFinished: {\n"
    "                Config.options.background.widgets.sticker.size = root.widgetSize\n"
    "                root.widgetSize = Qt.binding(() => Config.options.background.widgets.sticker.size)\n"
    "            }",
)

# Block stale Config writes during preset apply and signal WidgetsLoader to remount delegates cleanly.
replace_exact(
    "services/Presets.qml",
    "    signal renamed(string oldName, string newName)",
    "    signal renamed(string oldName, string newName)\n"
    "    signal presetApplied()\n\n"
    "    Timer {\n"
    "        id: presetApplyFinishTimer\n"
    "        interval: 250\n"
    "        repeat: false\n"
    "        onTriggered: {\n"
    "            Config.blockWrites = false\n"
    "            root.presetApplied()\n"
    "        }\n"
    "    }",
)
for apply_cmd in (
    '        Quickshell.execDetached(["bash", Directories.presetsScriptPath, "--apply", name])',
    '        Quickshell.execDetached(["bash", Directories.presetsScriptPath, "--apply", name, "--online"])',
    '        Quickshell.execDetached(["bash", Directories.presetsScriptPath, "--apply", name, "--imported"])',
):
    replace_exact(
        "services/Presets.qml",
        apply_cmd,
        "        Config.blockWrites = true\n"
        + apply_cmd
        + "\n        presetApplyFinishTimer.restart()",
    )

replace_exact(
    "modules/ii/background/WidgetsLoader.qml",
    "import qs\n"
    "import qs.modules.common",
    "import qs\n"
    "import qs.services\n"
    "import qs.modules.common",
)
replace_exact(
    "modules/ii/background/WidgetsLoader.qml",
    "    readonly property bool onThisScreen: Config.options.background.screenList.length === 0",
    "    property bool presetRemounting: false\n\n"
    "    Timer {\n"
    "        id: presetRemountTimer\n"
    "        interval: 60\n"
    "        repeat: false\n"
    "        onTriggered: root.presetRemounting = false\n"
    "    }\n\n"
    "    Connections {\n"
    "        target: Presets\n"
    "        function onPresetApplied() {\n"
    "            root.presetRemounting = true\n"
    "            presetRemountTimer.restart()\n"
    "        }\n"
    "    }\n\n"
    "    readonly property bool onThisScreen: Config.options.background.screenList.length === 0",
)
replace_exact(
    "modules/ii/background/WidgetsLoader.qml",
    "            shown: Config.options.background.widgets[loaderDelegate.modelData.key].enable\n"
    "                && loaderDelegate.enableLoading",
    "            shown: Config.options.background.widgets[loaderDelegate.modelData.key].enable\n"
    "                && loaderDelegate.enableLoading\n"
    "                && !root.presetRemounting",
)

# Flush Config.json before saving/overwriting presets so a single overwrite captures recent edits.
replace_exact(
    "modules/common/Config.qml",
    "    Timer {\n"
    "        id: fileReloadTimer",
    "    function flush() {\n"
    "        fileWriteTimer.stop()\n"
    "        if (!root.blockWrites) configFileView.writeAdapter()\n"
    "    }\n\n"
    "    Timer {\n"
    "        id: fileReloadTimer",
)
replace_exact(
    "services/Presets.qml",
    "    Process {\n"
    "        id: overwriteProc\n"
    "        onExited: root.refresh()\n"
    "    }",
    "    Process {\n"
    "        id: overwriteProc\n"
    "        onExited: root.refresh()\n"
    "    }\n\n"
    "    Timer {\n"
    "        id: pendingSaveTimer\n"
    "        interval: 60\n"
    "        repeat: false\n"
    "        property var pendingCmd: []\n"
    "        property bool isOverwrite: false\n"
    "        onTriggered: {\n"
    "            if (pendingSaveTimer.pendingCmd.length === 0) return\n"
    "            if (pendingSaveTimer.isOverwrite) {\n"
    "                overwriteProc.command = pendingSaveTimer.pendingCmd\n"
    "                overwriteProc.running = true\n"
    "            } else {\n"
    "                saveProc.command = pendingSaveTimer.pendingCmd\n"
    "                saveProc.running = true\n"
    "            }\n"
    "        }\n"
    "    }",
)
replace_exact(
    "services/Presets.qml",
    '        saveProc.command = ["bash", Directories.presetsScriptPath, "--save", name, description]\n'
    "        saveProc.running = true",
    "        Config.flush()\n"
    '        pendingSaveTimer.pendingCmd = ["bash", Directories.presetsScriptPath, "--save", name, description]\n'
    "        pendingSaveTimer.isOverwrite = false\n"
    "        pendingSaveTimer.restart()",
)
replace_exact(
    "services/Presets.qml",
    '        overwriteProc.command = ["bash", Directories.presetsScriptPath, "--save", name]\n'
    "        overwriteProc.running = true",
    "        Config.flush()\n"
    '        pendingSaveTimer.pendingCmd = ["bash", Directories.presetsScriptPath, "--save", name]\n'
    "        pendingSaveTimer.isOverwrite = true\n"
    "        pendingSaveTimer.restart()",
)

# Invisible vertical scroll on normal Settings nav rail.
replace_exact(
    "modules/ii/settings/SettingsContent.qml",
    "                    NavigationRailTabArray {\n"
    "                        currentIndex: root.currentPage\n"
    "                        expanded: navRail.expanded\n"
    '                        colToggled: root.showingProfile ? "transparent" : Appearance.colors.colSecondaryContainer',
    "                    Flickable {\n"
    "                        id: navRailFlick\n"
    "                        Layout.fillWidth: true\n"
    "                        Layout.fillHeight: true\n"
    "                        clip: true\n"
    "                        contentWidth: width\n"
    "                        contentHeight: navTabArray.implicitHeight + 12\n"
    "                        flickableDirection: Flickable.VerticalFlick\n"
    "                        boundsBehavior: Flickable.StopAtBounds\n\n"
    "                        WheelHandler {\n"
    "                            enabled: navRailFlick.contentHeight > navRailFlick.height\n"
    "                            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad\n"
    "                            onWheel: event => {\n"
    "                                const delta = Math.abs(event.angleDelta.y) > 0 ? event.angleDelta.y : event.angleDelta.x;\n"
    "                                navRailFlick.contentY = Math.max(0, Math.min(navRailFlick.contentHeight - navRailFlick.height, navRailFlick.contentY - delta));\n"
    "                            }\n"
    "                        }\n\n"
    "                        NavigationRailTabArray {\n"
    "                            id: navTabArray\n"
    "                            width: navRailFlick.width\n"
    "                            currentIndex: root.currentPage\n"
    "                            expanded: navRail.expanded\n"
    '                            colToggled: root.showingProfile ? "transparent" : Appearance.colors.colSecondaryContainer',
)
replace_exact(
    "modules/ii/settings/SettingsContent.qml",
    "                                showToggledHighlight: false\n"
    "                            }\n"
    "                        }\n"
    "                    }\n"
    "                }\n"
    "            }",
    "                                showToggledHighlight: false\n"
    "                            }\n"
    "                        }\n"
    "                        }\n"
    "                    }\n"
    "                }\n"
    "            }",
)

# Dashboard responsiveness & invisible scroll on Dashboard group rail.
replace_exact(
    "modules/ii/settings/Dashboard.qml",
    "            minimumSize: Qt.size(900, 600)",
    "            minimumSize: Qt.size(640, 480)",
)
replace_exact(
    "modules/ii/settings/DashboardGroupRail.qml",
    "    readonly property real boxSize: Math.max(44, Math.min(64, (height - minGap * (groups.length - 1)) / Math.max(1, groups.length)))\n\n"
    "    signal picked(string id)\n\n"
    "    spacing: groups.length > 1 ? Math.min(maxGap, Math.max(minGap, (height - boxSize * groups.length) / (groups.length - 1))) : 0",
    "    readonly property real boxSize: 56\n"
    "    implicitHeight: groups.length * boxSize + Math.max(0, groups.length - 1) * spacing + 12\n\n"
    "    signal picked(string id)\n\n"
    "    spacing: 8",
)
replace_exact(
    "modules/ii/settings/DashboardSettingsPage.qml",
    "    readonly property real rowHeight: 140\n"
    "    readonly property real headerHeight: 36\n"
    "    readonly property real gap: 12",
    "    readonly property real rowHeight: 140\n"
    "    readonly property real headerHeight: 36\n"
    "    readonly property real gap: 12\n"
    "    readonly property int gridCols: (flick.width > 0 && flick.width < 760) ? 2 : 4",
)
replace_exact(
    "modules/ii/settings/DashboardSettingsPage.qml",
    "        tall.forEach(card => placed.push({ entry: card, w: 3, h: spanOf(card)[1] }));\n"
    "        side.forEach(card => placed.push({ entry: card, w: 1, h: 1 }));\n"
    "        let remaining = capacity;\n"
    "        let rowStart = placed.length;\n"
    "        const ghosts = wides.length === 0 ? enables.map(() => ({ ghost: true })) : [];\n"
    "        fulls.concat(ghosts, wides, smalls).forEach(card => {\n"
    "            const span = card.ghost ? 1 : spanOf(card)[0];",
    "        tall.forEach(card => placed.push({ entry: card, w: Math.min(3, capacity), h: spanOf(card)[1] }));\n"
    "        side.forEach(card => placed.push({ entry: card, w: 1, h: 1 }));\n"
    "        let remaining = capacity;\n"
    "        let rowStart = placed.length;\n"
    "        const ghosts = wides.length === 0 ? enables.map(() => ({ ghost: true })) : [];\n"
    "        fulls.concat(ghosts, wides, smalls).forEach(card => {\n"
    "            const span = card.ghost ? 1 : Math.min(spanOf(card)[0], capacity);",
)
replace_exact(
    "modules/ii/settings/DashboardSettingsPage.qml",
    "    function computeLayout(tokens) {\n"
    "        const items = [];",
    "    function computeLayout(tokens) {\n"
    "        const cols = root.gridCols;\n"
    "        const items = [];",
)
replace_exact(
    "modules/ii/settings/DashboardSettingsPage.qml",
    '                if (header) items.push({ entry: header, w: 4, h: 1, header: true });\n'
    "                packRows(groups[groupId], 4).forEach(p => items.push(p));",
    '                if (header) items.push({ entry: header, w: cols, h: 1, header: true });\n'
    "                packRows(groups[groupId], cols).forEach(p => items.push(p));",
)
replace_exact(
    "modules/ii/settings/DashboardSettingsPage.qml",
    '                    items.push({ entry: e, w: 4, h: 1, header: true });\n'
    "                    const cards = [];\n"
    "                    i++;\n"
    '                    while (i < allEntries.length && allEntries[i].kind === "card") {\n'
    "                        if (isVisibleEntry(allEntries[i])) cards.push(allEntries[i]);\n"
    "                        i++;\n"
    "                    }\n"
    "                    packRows(cards, 4).forEach(p => items.push(p));\n"
    "                } else {\n"
    "                    const s = spanOf(e);\n"
    "                    items.push({ entry: e, w: s[0], h: s[1] });",
    '                    items.push({ entry: e, w: cols, h: 1, header: true });\n'
    "                    const cards = [];\n"
    "                    i++;\n"
    '                    while (i < allEntries.length && allEntries[i].kind === "card") {\n'
    "                        if (isVisibleEntry(allEntries[i])) cards.push(allEntries[i]);\n"
    "                        i++;\n"
    "                    }\n"
    "                    packRows(cards, cols).forEach(p => items.push(p));\n"
    "                } else {\n"
    "                    const s = spanOf(e);\n"
    "                    items.push({ entry: e, w: Math.min(s[0], cols), h: s[1] });",
)
replace_exact(
    "modules/ii/settings/DashboardSettingsPage.qml",
    "                occ.push([false, false, false, false]);",
    "                occ.push(Array(cols).fill(false));",
)
replace_exact(
    "modules/ii/settings/DashboardSettingsPage.qml",
    "                occ[r] = [true, true, true, true];\n"
    "                rowH[r] = headerHeight;\n"
    "                map[it.entry.id] = { col: 0, row: r, w: 4, h: 1, header: true };",
    "                occ[r] = Array(cols).fill(true);\n"
    "                rowH[r] = headerHeight;\n"
    "                map[it.entry.id] = { col: 0, row: r, w: cols, h: 1, header: true };",
)
replace_exact(
    "modules/ii/settings/DashboardSettingsPage.qml",
    "                for (let c = 0; c + it.w <= 4; c++) {",
    "                for (let c = 0; c + it.w <= cols; c++) {",
)
replace_exact(
    "modules/ii/settings/DashboardSettingsPage.qml",
    "                    if (r + dr >= occ.length || c + dc < 0 || c + dc > 3 || occ[r + dr][c + dc]) return false;",
    "                    if (r + dr >= occ.length || c + dc < 0 || c + dc >= cols || occ[r + dr][c + dc]) return false;",
)
replace_exact(
    "modules/ii/settings/DashboardSettingsPage.qml",
    "        DashboardGroupRail {\n"
    "            id: rail\n"
    "            anchors.left: parent.left\n"
    "            anchors.top: parent.top\n"
    "            anchors.bottom: parent.bottom\n"
    "            width: 70\n"
    "            groups: root.railGroups\n"
    "            current: root.group\n"
    "            dimmed: root.railDimmed\n"
    "            onPicked: id => { GlobalStates.dashboardGroup = id; }\n"
    "        }\n\n"
    "        Flickable {\n"
    "            id: chipsRow\n"
    "            anchors.left: rail.right",
    "        Flickable {\n"
    "            id: railFlick\n"
    "            anchors.left: parent.left\n"
    "            anchors.top: parent.top\n"
    "            anchors.bottom: parent.bottom\n"
    "            width: 74\n"
    "            clip: true\n"
    "            contentWidth: width\n"
    "            contentHeight: rail.implicitHeight\n"
    "            flickableDirection: Flickable.VerticalFlick\n"
    "            boundsBehavior: Flickable.StopAtBounds\n\n"
    "            WheelHandler {\n"
    "                enabled: railFlick.contentHeight > railFlick.height\n"
    "                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad\n"
    "                onWheel: event => {\n"
    "                    const delta = Math.abs(event.angleDelta.y) > 0 ? event.angleDelta.y : event.angleDelta.x;\n"
    "                    railFlick.contentY = Math.max(0, Math.min(railFlick.contentHeight - railFlick.height, railFlick.contentY - delta));\n"
    "                }\n"
    "            }\n\n"
    "            DashboardGroupRail {\n"
    "                id: rail\n"
    "                width: railFlick.width\n"
    "                height: Math.max(railFlick.height, implicitHeight)\n"
    "                groups: root.railGroups\n"
    "                current: root.group\n"
    "                dimmed: root.railDimmed\n"
    "                onPicked: id => { GlobalStates.dashboardGroup = id; }\n"
    "            }\n"
    "        }\n\n"
    "        Flickable {\n"
    "            id: chipsRow\n"
    "            anchors.left: railFlick.right",
)
replace_exact(
    "modules/ii/settings/DashboardSettingsPage.qml",
    "        Flickable {\n"
    "            id: flick\n"
    "            anchors.left: rail.right",
    "        Flickable {\n"
    "            id: flick\n"
    "            anchors.left: railFlick.right",
)
replace_exact(
    "modules/ii/settings/DashboardSettingsPage.qml",
    "                        readonly property real colW: (canvas.width - root.gap * 3) / 4",
    "                        readonly property real colW: (canvas.width - root.gap * (root.gridCols - 1)) / root.gridCols",
)

# Invisible vertical scroll on top-right sidebar (so calendar never pushes elements out of frame).
replace_exact(
    "modules/common/widgets/ReorderableColumn.qml",
    '    property string fillKey: ""\n'
    "    property real fillMinHeight: 60",
    '    property string fillKey: ""\n'
    "    property real fillMinHeight: 60\n"
    "    property real viewportHeight: height",
)
replace_exact(
    "modules/common/widgets/ReorderableColumn.qml",
    "        const remaining = root.height - others - Math.max(0, keys.length - 1) * root.itemSpacing\n"
    "        return Math.max(root.fillMinHeight, remaining)\n"
    "    }",
    "        const remaining = root.viewportHeight - others - Math.max(0, keys.length - 1) * root.itemSpacing\n"
    "        return Math.max(root.fillMinHeight, remaining)\n"
    "    }\n\n"
    "    readonly property real totalHeight: {\n"
    "        const keys = root.shownKeys()\n"
    "        let total = 0\n"
    "        for (let i = 0; i < keys.length; i++) total += root.effectiveHeight(keys[i])\n"
    "        return total + Math.max(0, keys.length - 1) * root.itemSpacing\n"
    "    }",
)
replace_exact(
    "modules/ii/sidebarRight/SidebarRightContent.qml",
    "        ReorderableColumn {\n"
    "            id: sectionColumn\n"
    "            anchors.fill: parent\n"
    "            anchors.margins: sidebarPadding\n"
    "            itemSpacing: sidebarPadding\n"
    "            order: root.sectionOrder\n"
    '            editMode: root.editMode && root.editTab === "layout"\n'
    '            fillKey: "notifications"\n'
    "            fillMinHeight: 120\n"
    "            onReordered: newOrder => Config.options.sidebar.sectionOrder = newOrder\n"
    "            componentForKey: key => root.sectionComponents[key] ?? null\n"
    "            isKeyActive: key => root.sectionActive(key)\n"
    "        }",
    "        Flickable {\n"
    "            id: sidebarFlick\n"
    "            anchors.fill: parent\n"
    "            anchors.margins: sidebarPadding\n"
    "            clip: true\n"
    "            contentWidth: width\n"
    "            contentHeight: Math.max(height, sectionColumn.totalHeight)\n"
    "            flickableDirection: Flickable.VerticalFlick\n"
    "            boundsBehavior: Flickable.StopAtBounds\n"
    "            interactive: !root.editMode\n\n"
    "            TouchpadScrollArea {\n"
    "                flickable: sidebarFlick\n"
    "            }\n\n"
    "            ReorderableColumn {\n"
    "                id: sectionColumn\n"
    "                width: sidebarFlick.width\n"
    "                height: Math.max(sidebarFlick.height, totalHeight)\n"
    "                viewportHeight: sidebarFlick.height\n"
    "                itemSpacing: sidebarPadding\n"
    "                order: root.sectionOrder\n"
    '                editMode: root.editMode && root.editTab === "layout"\n'
    '                fillKey: "notifications"\n'
    "                fillMinHeight: 120\n"
    "                onReordered: newOrder => Config.options.sidebar.sectionOrder = newOrder\n"
    "                componentForKey: key => root.sectionComponents[key] ?? null\n"
    "                isKeyActive: key => root.sectionActive(key)\n"
    "            }\n"
    "        }",
)

# Dashboard text overflow & narrow-window responsiveness across Settings, Media, Wallpapers, Home, and header bar.
replace_exact(
    "modules/common/widgets/DashboardCard.qml",
    "    radius: cardRadius",
    "    radius: cardRadius\n"
    "    clip: true",
)

replace_exact(
    "modules/ii/settings/DashboardContent.qml",
    "                    StyledText {\n"
    "                        text: SystemInfo.distroName\n"
    "                        font.pixelSize: Appearance.font.pixelSize.normal\n"
    "                        font.weight: Font.Medium\n"
    "                        color: ui.fgSurface\n"
    "                    }",
    "                    StyledText {\n"
    "                        visible: headerBar.width >= 880\n"
    "                        text: SystemInfo.distroName\n"
    "                        font.pixelSize: Appearance.font.pixelSize.normal\n"
    "                        font.weight: Font.Medium\n"
    "                        color: ui.fgSurface\n"
    "                    }",
)

replace_exact(
    "modules/ii/settings/DashboardSelectCard.qml",
    "                    Layout.fillWidth: true\n"
    "                    Layout.preferredWidth: implicitWidth\n"
    "                    implicitHeight: 44\n"
    "                    horizontalPadding: 20",
    "                    Layout.fillWidth: true\n"
    "                    Layout.preferredWidth: 1\n"
    "                    implicitHeight: 44\n"
    "                    horizontalPadding: 8\n"
    "                    clip: true",
)
replace_exact(
    "modules/ii/settings/DashboardSelectCard.qml",
    "                        RowLayout {\n"
    "                            id: optionRow\n"
    "                            anchors.centerIn: parent\n"
    "                            spacing: 6",
    "                        RowLayout {\n"
    "                            id: optionRow\n"
    "                            anchors.centerIn: parent\n"
    "                            width: Math.min(implicitWidth, parent.width)\n"
    "                            spacing: 6",
)
replace_exact(
    "modules/ii/settings/DashboardSelectCard.qml",
    "                            StyledText {\n"
    "                                text: option.modelData.displayName\n"
    "                                font.pixelSize: Appearance.font.pixelSize.small\n"
    "                                font.weight: Font.Medium\n"
    "                                color: option.selected ? Appearance.colors.colOnTertiary : Appearance.colors.colOnTertiaryContainer\n"
    "                            }",
    "                            StyledText {\n"
    "                                Layout.fillWidth: true\n"
    "                                elide: Text.ElideRight\n"
    "                                text: option.modelData.displayName\n"
    "                                font.pixelSize: Appearance.font.pixelSize.small\n"
    "                                font.weight: Font.Medium\n"
    "                                color: option.selected ? Appearance.colors.colOnTertiary : Appearance.colors.colOnTertiaryContainer\n"
    "                            }",
)

replace_exact(
    "modules/ii/settings/DashboardWallpaperToolsCard.qml",
    "                    Layout.fillWidth: true\n"
    "                    Layout.preferredWidth: 1\n"
    "                    implicitHeight: 40\n"
    "                    buttonRadius: 20",
    "                    Layout.fillWidth: true\n"
    "                    Layout.preferredWidth: 1\n"
    "                    implicitHeight: 40\n"
    "                    horizontalPadding: 8\n"
    "                    clip: true\n"
    "                    buttonRadius: 20",
)
replace_exact(
    "modules/ii/settings/DashboardWallpaperToolsCard.qml",
    "                        StyledText {\n"
    "                            text: tool.modelData.label\n"
    "                            font.pixelSize: Appearance.font.pixelSize.small\n"
    "                            font.weight: Font.Medium\n"
    "                            color: tool.modelData.primary ? Appearance.colors.colOnPrimary : Appearance.colors.colOnPrimaryContainer\n"
    "                        }",
    "                        StyledText {\n"
    "                            Layout.maximumWidth: Math.max(20, tool.width - 42)\n"
    "                            elide: Text.ElideRight\n"
    "                            text: tool.modelData.label\n"
    "                            font.pixelSize: Appearance.font.pixelSize.small\n"
    "                            font.weight: Font.Medium\n"
    "                            color: tool.modelData.primary ? Appearance.colors.colOnPrimary : Appearance.colors.colOnPrimaryContainer\n"
    "                        }",
)

replace_exact(
    "modules/ii/settings/DashboardStyleCard.qml",
    "            ColumnLayout {\n"
    "                spacing: 0\n\n"
    "                StyledText {\n"
    '                    text: Translation.tr("Settings Panel")\n'
    "                    font.pixelSize: Appearance.font.pixelSize.larger\n"
    "                    font.weight: Font.DemiBold\n"
    "                    color: Appearance.colors.colOnLayer1\n"
    "                }\n"
    "                StyledText {\n"
    '                    text: Translation.tr("Choose how settings open")\n'
    "                    font.pixelSize: Appearance.font.pixelSize.smaller\n"
    "                    color: Appearance.colors.colSubtext\n"
    "                }\n"
    "            }",
    "            ColumnLayout {\n"
    "                Layout.fillWidth: true\n"
    "                spacing: 0\n\n"
    "                StyledText {\n"
    "                    Layout.fillWidth: true\n"
    "                    elide: Text.ElideRight\n"
    '                    text: Translation.tr("Settings Panel")\n'
    "                    font.pixelSize: Appearance.font.pixelSize.larger\n"
    "                    font.weight: Font.DemiBold\n"
    "                    color: Appearance.colors.colOnLayer1\n"
    "                }\n"
    "                StyledText {\n"
    "                    Layout.fillWidth: true\n"
    "                    elide: Text.ElideRight\n"
    '                    text: Translation.tr("Choose how settings open")\n'
    "                    font.pixelSize: Appearance.font.pixelSize.smaller\n"
    "                    color: Appearance.colors.colSubtext\n"
    "                }\n"
    "            }",
)
replace_exact(
    "modules/ii/settings/DashboardStyleCard.qml",
    "                    Layout.fillWidth: true\n"
    "                    Layout.fillHeight: true\n"
    "                    Layout.preferredWidth: 1\n"
    "                    buttonRadius: Appearance.rounding.large",
    "                    Layout.fillWidth: true\n"
    "                    Layout.fillHeight: true\n"
    "                    Layout.preferredWidth: 1\n"
    "                    horizontalPadding: 8\n"
    "                    clip: true\n"
    "                    buttonRadius: Appearance.rounding.large",
)
replace_exact(
    "modules/ii/settings/DashboardStyleCard.qml",
    "                        StyledText {\n"
    "                            Layout.alignment: Qt.AlignHCenter\n"
    "                            text: option.modelData.name\n"
    "                            font.pixelSize: Appearance.font.pixelSize.larger\n"
    "                            font.weight: Font.DemiBold\n"
    "                            color: option.selected ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer\n"
    "                        }",
    "                        StyledText {\n"
    "                            Layout.fillWidth: true\n"
    "                            horizontalAlignment: Text.AlignHCenter\n"
    "                            elide: Text.ElideRight\n"
    "                            text: option.modelData.name\n"
    "                            font.pixelSize: Appearance.font.pixelSize.larger\n"
    "                            font.weight: Font.DemiBold\n"
    "                            color: option.selected ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer\n"
    "                        }",
)

replace_exact(
    "modules/ii/settings/DashboardHomePage.qml",
    "                            RippleButton {\n"
    "                                Layout.fillWidth: true\n"
    "                                implicitHeight: 38\n"
    "                                buttonRadius: 19\n"
    "                                colBackground: Appearance.colors.colTertiary\n"
    "                                colBackgroundHover: Appearance.colors.colTertiary\n"
    "                                colRipple: Qt.rgba(1, 1, 1, 0.3)\n"
    "                                downAction: () => DotsUpdater.runSystemUpdate()\n"
    "                                contentItem: RowLayout {\n"
    "                                    spacing: 6\n"
    "                                    Item { Layout.fillWidth: true }\n"
    "                                    MaterialSymbol {\n"
    '                                        text: "system_update_alt"\n'
    "                                        iconSize: 18\n"
    "                                        color: Appearance.colors.colOnTertiary\n"
    "                                    }\n"
    "                                    StyledText {\n"
    '                                        text: Translation.tr("Update system")\n'
    "                                        font.weight: Font.Medium\n"
    "                                        color: Appearance.colors.colOnTertiary\n"
    "                                    }\n"
    "                                    Item { Layout.fillWidth: true }\n"
    "                                }\n"
    "                            }\n\n"
    "                            RippleButton {\n"
    "                                Layout.fillWidth: true\n"
    "                                implicitHeight: 38\n"
    "                                buttonRadius: 19\n"
    "                                colBackground: Qt.rgba(1, 1, 1, 0.12)\n"
    "                                colBackgroundHover: Qt.rgba(1, 1, 1, 0.22)\n"
    "                                downAction: () => DotsUpdater.runUpdateDots()\n"
    "                                contentItem: RowLayout {\n"
    "                                    spacing: 6\n"
    "                                    Item { Layout.fillWidth: true }\n"
    "                                    MaterialSymbol {\n"
    '                                        text: "deployed_code_update"\n'
    "                                        iconSize: 18\n"
    "                                        color: Appearance.colors.colOnTertiaryContainer\n"
    "                                    }\n"
    "                                    StyledText {\n"
    '                                        text: Translation.tr("Update Dots")\n'
    "                                        font.weight: Font.Medium\n"
    "                                        color: Appearance.colors.colOnTertiaryContainer\n"
    "                                    }\n"
    "                                    Item { Layout.fillWidth: true }\n"
    "                                }\n"
    "                            }",
    "                            RippleButton {\n"
    "                                id: sysUpdBtn\n"
    "                                Layout.fillWidth: true\n"
    "                                Layout.preferredWidth: 1\n"
    "                                implicitHeight: 38\n"
    "                                horizontalPadding: 8\n"
    "                                clip: true\n"
    "                                buttonRadius: 19\n"
    "                                colBackground: Appearance.colors.colTertiary\n"
    "                                colBackgroundHover: Appearance.colors.colTertiary\n"
    "                                colRipple: Qt.rgba(1, 1, 1, 0.3)\n"
    "                                downAction: () => DotsUpdater.runSystemUpdate()\n"
    "                                contentItem: RowLayout {\n"
    "                                    spacing: 6\n"
    "                                    Item { Layout.fillWidth: true }\n"
    "                                    MaterialSymbol {\n"
    '                                        text: "system_update_alt"\n'
    "                                        iconSize: 18\n"
    "                                        color: Appearance.colors.colOnTertiary\n"
    "                                    }\n"
    "                                    StyledText {\n"
    "                                        Layout.maximumWidth: Math.max(20, sysUpdBtn.width - 42)\n"
    "                                        elide: Text.ElideRight\n"
    '                                        text: Translation.tr("Update system")\n'
    "                                        font.weight: Font.Medium\n"
    "                                        color: Appearance.colors.colOnTertiary\n"
    "                                    }\n"
    "                                    Item { Layout.fillWidth: true }\n"
    "                                }\n"
    "                            }\n\n"
    "                            RippleButton {\n"
    "                                id: dotsUpdBtn\n"
    "                                Layout.fillWidth: true\n"
    "                                Layout.preferredWidth: 1\n"
    "                                implicitHeight: 38\n"
    "                                horizontalPadding: 8\n"
    "                                clip: true\n"
    "                                buttonRadius: 19\n"
    "                                colBackground: Qt.rgba(1, 1, 1, 0.12)\n"
    "                                colBackgroundHover: Qt.rgba(1, 1, 1, 0.22)\n"
    "                                downAction: () => DotsUpdater.runUpdateDots()\n"
    "                                contentItem: RowLayout {\n"
    "                                    spacing: 6\n"
    "                                    Item { Layout.fillWidth: true }\n"
    "                                    MaterialSymbol {\n"
    '                                        text: "deployed_code_update"\n'
    "                                        iconSize: 18\n"
    "                                        color: Appearance.colors.colOnTertiaryContainer\n"
    "                                    }\n"
    "                                    StyledText {\n"
    "                                        Layout.maximumWidth: Math.max(20, dotsUpdBtn.width - 42)\n"
    "                                        elide: Text.ElideRight\n"
    '                                        text: Translation.tr("Update Dots")\n'
    "                                        font.weight: Font.Medium\n"
    "                                        color: Appearance.colors.colOnTertiaryContainer\n"
    "                                    }\n"
    "                                    Item { Layout.fillWidth: true }\n"
    "                                }\n"
    "                            }",
)

replace_exact(
    "modules/ii/settings/DashboardMediaPage.qml",
    "                        font.pixelSize: 34",
    "                        font.pixelSize: Math.max(20, Math.min(34, Math.round(root.width * 0.032)))",
)
replace_exact(
    "modules/ii/settings/DashboardMediaPage.qml",
    "                    RowLayout {\n"
    "                        Layout.fillWidth: true\n"
    "                        spacing: 14",
    "                    RowLayout {\n"
    "                        Layout.fillWidth: true\n"
    "                        spacing: root.width < 820 ? 6 : 14",
)

# Respect float bar top/bottom gap even when Dynamic Island is enabled in center-only mode.
replace_exact(
    "modules/ii/bar/BarContent.qml",
    "        height: GlobalStates.dynamicIslandEnabled ? parent.height : parent.height - (Config.options.bar.cornerStyle === 1 ? Appearance.sizes.hyprlandGapsOut * 2 : 0)",
    "        height: parent.height - (Config.options.bar.cornerStyle === 1 ? Appearance.sizes.hyprlandGapsOut * 2 : 0)",
)

# Hide notification bell icon in bar when showUnreadCount is disabled.
replace_exact(
    "modules/ii/bar/SystemIcons.qml",
    "            active: Notifications.silent || Notifications.unread > 0",
    "            active: Config.options.bar.indicators.notifications.showUnreadCount && (Notifications.silent || Notifications.unread > 0)",
)
replace_exact(
    "modules/ii/bar/DiIdle.qml",
    "                reveal: (Notifications.unread ?? 0) > 0",
    "                reveal: Config.options.bar.indicators.notifications.showUnreadCount && (Notifications.unread ?? 0) > 0",
)

# Native "top" position support for Dock.
replace_exact(
    "modules/common/DockStyle.qml",
    '    readonly property bool vertical: position !== "bottom"\n\n'
    "    function mTop(inner, outer, alongStart) {\n"
    "        return vertical ? (alongStart ?? 0) : inner;\n"
    "    }\n\n"
    "    function mBottom(inner, outer, alongEnd) {\n"
    "        return vertical ? (alongEnd ?? 0) : outer;\n"
    "    }",
    '    readonly property bool vertical: position === "left" || position === "right"\n\n'
    "    function mTop(inner, outer, alongStart) {\n"
    '        return vertical ? (alongStart ?? 0) : (position === "top" ? outer : inner);\n'
    "    }\n\n"
    "    function mBottom(inner, outer, alongEnd) {\n"
    '        return vertical ? (alongEnd ?? 0) : (position === "top" ? inner : outer);\n'
    "    }",
)
replace_exact(
    "modules/common/DockStyle.qml",
    '    readonly property int popupAwayEdge: position === "left" ? Edges.Right\n'
    '        : position === "right" ? Edges.Left\n'
    "        : Edges.Top",
    '    readonly property int popupAwayEdge: position === "left" ? Edges.Right\n'
    '        : position === "right" ? Edges.Left\n'
    '        : position === "top" ? Edges.Bottom\n'
    "        : Edges.Top",
)
replace_exact(
    "modules/ii/dock/Dock.qml",
    '            readonly property bool vertical: position !== "bottom"',
    '            readonly property bool vertical: position === "left" || position === "right"',
)
replace_exact(
    "modules/ii/dock/Dock.qml",
    "            anchors {\n"
    "                top: dockRoot.vertical\n"
    "                bottom: true\n"
    '                left: dockRoot.position !== "right"\n'
    '                right: dockRoot.position !== "left"\n'
    "            }\n"
    "            margins {\n"
    '                bottom: dockRoot.hug && dockRoot.position === "bottom" ? -dockRoot.gap : 0\n'
    '                left: dockRoot.hug && dockRoot.position === "left" ? -dockRoot.gap : 0\n'
    '                right: dockRoot.hug && dockRoot.position === "right" ? -dockRoot.gap : 0\n'
    "            }",
    "            anchors {\n"
    '                top: dockRoot.vertical || dockRoot.position === "top"\n'
    '                bottom: dockRoot.vertical || dockRoot.position === "bottom"\n'
    '                left: dockRoot.position !== "right"\n'
    '                right: dockRoot.position !== "left"\n'
    "            }\n"
    "            margins {\n"
    '                top: dockRoot.hug && dockRoot.position === "top" ? -dockRoot.gap : 0\n'
    '                bottom: dockRoot.hug && dockRoot.position === "bottom" ? -dockRoot.gap : 0\n'
    '                left: dockRoot.hug && dockRoot.position === "left" ? -dockRoot.gap : 0\n'
    '                right: dockRoot.hug && dockRoot.position === "right" ? -dockRoot.gap : 0\n'
    "            }",
)
replace_exact(
    "modules/ii/dock/Dock.qml",
    "                anchors {\n"
    "                    top: dockRoot.vertical || dockRoot.macos ? undefined : parent.top\n"
    "                    topMargin: dockMouseArea.offset\n"
    "                    bottom: dockRoot.macos ? parent.bottom : undefined",
    "                anchors {\n"
    '                    top: (dockRoot.position === "bottom" && !dockRoot.macos) || dockRoot.position === "top" ? parent.top : undefined\n'
    '                    topMargin: dockRoot.position === "top" ? -dockMouseArea.offset : dockMouseArea.offset\n'
    "                    bottom: dockRoot.macos ? parent.bottom : undefined",
)
replace_exact(
    "modules/ii/dock/Dock.qml",
    '                                edge: dockRoot.position === "left" ? 2 : dockRoot.position === "right" ? 3 : 1',
    '                                edge: dockRoot.position === "left" ? 2 : dockRoot.position === "right" ? 3 : dockRoot.position === "top" ? 0 : 1',
)
replace_exact(
    "modules/ii/dock/Dock.qml",
    '                            anchors.topMargin: dockRoot.position === "bottom" ? dockRoot.shadowMargin : 0\n'
    '                            anchors.bottomMargin: dockRoot.position === "bottom" ? dockRoot.gap : 0\n'
    "                            anchors.leftMargin: dockRoot.macos ? -DockMagnify.totalExtra / 2 : (dockRoot.position === \"left\" ? dockRoot.gap : dockRoot.position === \"right\" ? dockRoot.shadowMargin : 0)\n"
    "                            anchors.rightMargin: dockRoot.macos ? -DockMagnify.totalExtra / 2 : (dockRoot.position === \"right\" ? dockRoot.gap : dockRoot.position === \"left\" ? dockRoot.shadowMargin : 0)\n"
    "                            color: Config.options.dock.showBackground ? dockRoot.backgroundColor : \"transparent\"\n"
    "                            border.width: dockRoot.borderWidth\n"
    "                            border.color: Appearance.getColorFromName(Config.options.dock.borderColor)\n"
    "                            radius: Config.options.dock.radius\n"
    '                            topLeftRadius: dockRoot.hug && dockRoot.position === "left" ? 0 : radius\n'
    '                            bottomLeftRadius: dockRoot.hug && (dockRoot.position === "left" || dockRoot.position === "bottom") ? 0 : radius\n'
    '                            topRightRadius: dockRoot.hug && dockRoot.position === "right" ? 0 : radius\n'
    '                            bottomRightRadius: dockRoot.hug && (dockRoot.position === "right" || dockRoot.position === "bottom") ? 0 : radius',
    '                            anchors.topMargin: dockRoot.position === "bottom" ? dockRoot.shadowMargin : (dockRoot.position === "top" ? dockRoot.gap : 0)\n'
    '                            anchors.bottomMargin: dockRoot.position === "bottom" ? dockRoot.gap : (dockRoot.position === "top" ? dockRoot.shadowMargin : 0)\n'
    "                            anchors.leftMargin: dockRoot.macos ? -DockMagnify.totalExtra / 2 : (dockRoot.position === \"left\" ? dockRoot.gap : dockRoot.position === \"right\" ? dockRoot.shadowMargin : 0)\n"
    "                            anchors.rightMargin: dockRoot.macos ? -DockMagnify.totalExtra / 2 : (dockRoot.position === \"right\" ? dockRoot.gap : dockRoot.position === \"left\" ? dockRoot.shadowMargin : 0)\n"
    "                            color: Config.options.dock.showBackground ? dockRoot.backgroundColor : \"transparent\"\n"
    "                            border.width: dockRoot.borderWidth\n"
    "                            border.color: Appearance.getColorFromName(Config.options.dock.borderColor)\n"
    "                            radius: Config.options.dock.radius\n"
    '                            topLeftRadius: dockRoot.hug && (dockRoot.position === "left" || dockRoot.position === "top") ? 0 : radius\n'
    '                            bottomLeftRadius: dockRoot.hug && (dockRoot.position === "left" || dockRoot.position === "bottom") ? 0 : radius\n'
    '                            topRightRadius: dockRoot.hug && (dockRoot.position === "right" || dockRoot.position === "top") ? 0 : radius\n'
    '                            bottomRightRadius: dockRoot.hug && (dockRoot.position === "right" || dockRoot.position === "bottom") ? 0 : radius',
)
replace_exact(
    "modules/ii/dock/Dock.qml",
    "                        RoundCorner {\n"
    "                            glass: true\n"
    "                            visible: dockRoot.hug && Config.options.dock.showBackground && !dockRoot.glassHug\n"
    '                            anchors.right: dockRoot.vertical ? (dockRoot.position === "right" ? dockVisualBackground.right : undefined) : dockVisualBackground.left\n'
    "                            anchors.bottom: dockRoot.vertical ? dockVisualBackground.top : dockVisualBackground.bottom\n"
    '                            anchors.left: dockRoot.position === "left" ? dockVisualBackground.left : undefined\n'
    "                            implicitSize: Appearance.rounding.screenRounding\n"
    "                            color: dockRoot.backgroundColor\n"
    '                            corner: dockRoot.position === "left" ? RoundCorner.CornerEnum.BottomLeft : RoundCorner.CornerEnum.BottomRight\n'
    "                        }\n\n"
    "                        RoundCorner {\n"
    "                            glass: true\n"
    "                            visible: dockRoot.hug && Config.options.dock.showBackground && !dockRoot.glassHug\n"
    '                            anchors.left: dockRoot.vertical ? (dockRoot.position === "left" ? dockVisualBackground.left : undefined) : dockVisualBackground.right\n'
    "                            anchors.bottom: dockRoot.vertical ? undefined : dockVisualBackground.bottom\n"
    "                            anchors.top: dockRoot.vertical ? dockVisualBackground.bottom : undefined\n"
    '                            anchors.right: dockRoot.position === "right" ? dockVisualBackground.right : undefined\n'
    "                            implicitSize: Appearance.rounding.screenRounding\n"
    "                            color: dockRoot.backgroundColor\n"
    '                            corner: dockRoot.position === "left" ? RoundCorner.CornerEnum.TopLeft\n'
    '                                : dockRoot.position === "right" ? RoundCorner.CornerEnum.TopRight\n'
    "                                : RoundCorner.CornerEnum.BottomLeft\n"
    "                        }",
    "                        RoundCorner {\n"
    "                            glass: true\n"
    "                            visible: dockRoot.hug && Config.options.dock.showBackground && !dockRoot.glassHug\n"
    '                            anchors.right: dockRoot.vertical ? (dockRoot.position === "right" ? dockVisualBackground.right : undefined) : dockVisualBackground.left\n'
    '                            anchors.top: dockRoot.position === "top" ? dockVisualBackground.top : undefined\n'
    '                            anchors.bottom: dockRoot.vertical ? dockVisualBackground.top : (dockRoot.position === "bottom" ? dockVisualBackground.bottom : undefined)\n'
    '                            anchors.left: dockRoot.position === "left" ? dockVisualBackground.left : undefined\n'
    "                            implicitSize: Appearance.rounding.screenRounding\n"
    "                            color: dockRoot.backgroundColor\n"
    '                            corner: dockRoot.position === "left" ? RoundCorner.CornerEnum.BottomLeft\n'
    '                                : dockRoot.position === "top" ? RoundCorner.CornerEnum.TopRight\n'
    "                                : RoundCorner.CornerEnum.BottomRight\n"
    "                        }\n\n"
    "                        RoundCorner {\n"
    "                            glass: true\n"
    "                            visible: dockRoot.hug && Config.options.dock.showBackground && !dockRoot.glassHug\n"
    '                            anchors.left: dockRoot.vertical ? (dockRoot.position === "left" ? dockVisualBackground.left : undefined) : dockVisualBackground.right\n'
    '                            anchors.bottom: dockRoot.position === "bottom" ? dockVisualBackground.bottom : undefined\n'
    '                            anchors.top: dockRoot.vertical ? dockVisualBackground.bottom : (dockRoot.position === "top" ? dockVisualBackground.top : undefined)\n'
    '                            anchors.right: dockRoot.position === "right" ? dockVisualBackground.right : undefined\n'
    "                            implicitSize: Appearance.rounding.screenRounding\n"
    "                            color: dockRoot.backgroundColor\n"
    '                            corner: dockRoot.position === "left" ? RoundCorner.CornerEnum.TopLeft\n'
    '                                : dockRoot.position === "right" ? RoundCorner.CornerEnum.TopRight\n'
    '                                : dockRoot.position === "top" ? RoundCorner.CornerEnum.TopLeft\n'
    "                                : RoundCorner.CornerEnum.BottomLeft\n"
    "                        }",
)
replace_exact(
    "modules/ii/settings/pages/InterfaceConfig.qml",
    '                            { displayName: Translation.tr("Left"), icon: "dock_to_left", value: "left" },\n'
    '                            { displayName: Translation.tr("Bottom"), icon: "dock_to_bottom", value: "bottom" },\n'
    '                            { displayName: Translation.tr("Right"), icon: "dock_to_right", value: "right" }',
    '                            { displayName: Translation.tr("Left"), icon: "dock_to_left", value: "left" },\n'
    '                            { displayName: Translation.tr("Top"), icon: "dock_to_top", value: "top" },\n'
    '                            { displayName: Translation.tr("Bottom"), icon: "dock_to_bottom", value: "bottom" },\n'
    '                            { displayName: Translation.tr("Right"), icon: "dock_to_right", value: "right" }',
)
replace_exact(
    "modules/ii/settings/DashboardSettingsCatalog.qml",
    '{ displayName: Translation.tr("Left"), icon: "dock_to_left", value: "left" }, { displayName: Translation.tr("Bottom"), icon: "dock_to_bottom", value: "bottom" }, { displayName: Translation.tr("Right"), icon: "dock_to_right", value: "right" }',
    '{ displayName: Translation.tr("Left"), icon: "dock_to_left", value: "left" }, { displayName: Translation.tr("Top"), icon: "dock_to_top", value: "top" }, { displayName: Translation.tr("Bottom"), icon: "dock_to_bottom", value: "bottom" }, { displayName: Translation.tr("Right"), icon: "dock_to_right", value: "right" }',
)

# Center the launcher bar vertically when the dock is positioned at the top.
replace_exact(
    "modules/ii/overview/Overview.qml",
    "        readonly property bool barOverlapActive: panelWindow.barCenterOnly\n"
    "            && Config.options.bar.centerOnlyReserveFrame\n"
    "            && !Config.options.bar.bottom\n"
    "            && !Config.options.bar.autoHide.enable",
    "        readonly property bool barOverlapActive: panelWindow.barCenterOnly\n"
    "            && Config.options.bar.centerOnlyReserveFrame\n"
    "            && !Config.options.bar.bottom\n"
    "            && !Config.options.bar.autoHide.enable\n"
    "        readonly property bool dockAtTop: (Config.options.dock.enable ?? false)\n"
    '            && (Config.options.dock.position === "top")',
)
replace_exact(
    "modules/ii/overview/Overview.qml",
    "            transformOrigin: Item.Top\n"
    "            anchors {\n"
    "                horizontalCenter: parent.horizontalCenter\n"
    "                top: parent.top\n"
    "                topMargin: panelWindow.barOverlapActive\n"
    "                    ? Appearance.sizes.barHeight - Config.options.bar.frameThickness\n"
    "                    : 0\n"
    "            }",
    "            transformOrigin: panelWindow.dockAtTop ? Item.Center : Item.Top\n"
    "            anchors {\n"
    "                horizontalCenter: parent.horizontalCenter\n"
    "                top: panelWindow.dockAtTop ? undefined : parent.top\n"
    "                verticalCenter: panelWindow.dockAtTop ? parent.verticalCenter : undefined\n"
    "                topMargin: panelWindow.dockAtTop ? 0\n"
    "                    : (panelWindow.barOverlapActive\n"
    "                        ? Appearance.sizes.barHeight - Config.options.bar.frameThickness\n"
    "                        : 0)\n"
    "            }",
)

# Show auto-hide bar automatically when no window is active on the current workspace.
replace_exact(
    "modules/ii/bar/Bar.qml",
    "                property bool mustShow: hoverRegion.containsMouse || superShow\n"
    '                    || (Config.options.bar.autoHide.enable && GlobalStates.isFrameHovered(barRoot.screen?.name, Config.options.bar.bottom ? "bottom" : "top"))',
    "                property bool mustShow: hoverRegion.containsMouse || superShow\n"
    "                    || (!monitorHasFullscreen && !ToplevelManager.activeToplevel?.activated)\n"
    '                    || (Config.options.bar.autoHide.enable && GlobalStates.isFrameHovered(barRoot.screen?.name, Config.options.bar.bottom ? "bottom" : "top"))',
)

# Round outer corners of painted BarGroup segments adjacent to unpainted dynamicIsland.
replace_exact(
    "modules/ii/bar/BarGroup.qml",
    "    property real startRadius: {\n"
    "        if (totalCount <= 1) return fullRadius;\n"
    "        if (currentIndex === 0) return fullRadius;\n"
    "        return midRadius;\n"
    "    }\n"
    "    property real endRadius: {\n"
    "        if (totalCount <= 1) return fullRadius;\n"
    "        if (currentIndex === totalCount - 1) return fullRadius;\n"
    "        return midRadius;\n"
    "    }",
    "    property bool prevPainted: currentIndex > 0\n"
    "    property bool nextPainted: currentIndex < totalCount - 1\n"
    "    property real startRadius: {\n"
    "        if (totalCount <= 1 || !prevPainted) return fullRadius;\n"
    "        return midRadius;\n"
    "    }\n"
    "    property real endRadius: {\n"
    "        if (totalCount <= 1 || !nextPainted) return fullRadius;\n"
    "        return midRadius;\n"
    "    }",
)
replace_exact(
    "modules/ii/bar/BarContent.qml",
    "                Component {\n"
    "                    id: middleBarGroupDelegate\n"
    "                    BarGroup {\n"
    "                        Layout.fillHeight: true\n"
    "                        currentIndex: index\n"
    "                        widgetName: modelData\n"
    '                        paintBackground: modelData !== "dynamicIsland"\n'
    "                        totalCount: root.effectiveMiddleLayout.length",
    "                Component {\n"
    "                    id: middleBarGroupDelegate\n"
    "                    BarGroup {\n"
    "                        Layout.fillHeight: true\n"
    "                        currentIndex: index\n"
    "                        widgetName: modelData\n"
    '                        paintBackground: modelData !== "dynamicIsland"\n'
    '                        prevPainted: index > 0 && root.effectiveMiddleLayout[index - 1] !== "dynamicIsland"\n'
    '                        nextPainted: index < root.effectiveMiddleLayout.length - 1 && root.effectiveMiddleLayout[index + 1] !== "dynamicIsland"\n'
    "                        totalCount: root.effectiveMiddleLayout.length",
)

# Tighten Dynamic Island idle width and balance avatar/clock spacing.
replace_exact(
    "modules/ii/bar/DynamicIsland.qml",
    "    readonly property real idleCollapsedWidth: 144",
    "    readonly property real idleCollapsedWidth: 88",
)
replace_exact(
    "modules/ii/bar/DiIdle.qml",
    "    readonly property bool systemIconsElsewhere:\n"
    '        Config.options.bar.layouts.leftLayout.includes("systemIcons")\n'
    '        || Config.options.bar.layouts.rightLayout.includes("systemIcons")',
    "    readonly property bool systemIconsElsewhere:\n"
    '        Config.options.bar.layouts.leftLayout.includes("systemIcons")\n'
    '        || Config.options.bar.layouts.middleLayout.includes("systemIcons")\n'
    '        || Config.options.bar.layouts.rightLayout.includes("systemIcons")',
)
replace_exact(
    "modules/ii/bar/DiIdle.qml",
    "    RowLayout {\n"
    "        id: rightSideRow\n"
    "        anchors {\n"
    "            right: parent.right\n"
    "            rightMargin: 10\n"
    "            verticalCenter: parent.verticalCenter\n"
    "        }\n"
    "        spacing: 8\n\n"
    "        RowLayout {\n"
    "            id: idleIconsRow\n"
    "            Layout.alignment: Qt.AlignVCenter\n"
    "            spacing: 4",
    "    RowLayout {\n"
    "        id: rightSideRow\n"
    "        anchors {\n"
    "            right: parent.right\n"
    "            rightMargin: 12\n"
    "            verticalCenter: parent.verticalCenter\n"
    "        }\n"
    "        spacing: 8\n\n"
    "        RowLayout {\n"
    "            id: idleIconsRow\n"
    "            visible: implicitWidth > 0\n"
    "            Layout.alignment: Qt.AlignVCenter\n"
    "            spacing: 4",
)
replace_exact(
    "modules/ii/bar/DiIdle.qml",
    "        readonly property real computedIdleWidth: avatarRect.width\n"
    "            + (di.isMaterial ? 0 : 4)\n"
    "            + 10\n"
    "            + rightSideRow.implicitWidth\n"
    "            + 10",
    "        readonly property real computedIdleWidth: avatarRect.width\n"
    "            + (di.isMaterial ? 0 : 4)\n"
    "            + 10\n"
    "            + rightSideRow.implicitWidth\n"
    "            + 12",
)
PY
  '';
}
