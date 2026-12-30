{
  description = "end4-pC Quickshell integration for NixOS and Niri";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    end4-pc-src = {
      url = "github:pctrade/end4-pC/fdbcc083bc524ee8ec14251916740892ec7676c5";
      flake = false;
    };

    quickshell = {
      url = "github:quickshell-mirror/quickshell/v0.3.2";
      flake = false;
    };

    microtex-src = {
      url = "github:end-4/MicroTeX";
      flake = false;
    };

    breeze-plus-src = {
      url = "github:mjkim0727/breeze-plus";
      flake = false;
    };
  };

  outputs = {
    self,
    nixpkgs,
    quickshell,
    end4-pc-src,
    microtex-src,
    breeze-plus-src,
  }:
  let
    system = "x86_64-linux";
    pkgs = nixpkgs.legacyPackages.${system};

    sources = import ./packages/sources.nix {
      inherit pkgs end4-pc-src;
    };

    hmModule = import ./modules/home-manager.nix {
      inherit quickshell breeze-plus-src end4-pc-src;
      flakeSource = self.outPath;
    };
  in
  {
    nixosModules.default = import ./modules/nixos.nix {
      inherit microtex-src;
    };

    homeModules.default = hmModule;
    homeManagerModules.default = hmModule;

    packages.${system} = {
      default = sources.end4-pc;
      end4-pc = sources.end4-pc;

      end4-install = import ./packages/install.nix {
        inherit pkgs sources;
      };

      end4-install-presets = import ./packages/install-presets.nix {
        inherit pkgs;
      };

      end4-fonts = import ./packages/fonts.nix {
        inherit pkgs;
      };

      end4-setup-python = import ./packages/python-setup.nix {
        inherit pkgs;
        flakeSource = self.outPath;
      };
    };

    devShells.${system}.end4-python = import ./shells/end4-python.nix {
      inherit pkgs;
    };

    checks.${system}.end4-contract = pkgs.runCommand "end4-contract" { } ''
      test -f "${sources.end4-pc}/shell.qml"
      test -f "${sources.end4-pc}/services/NiriBackend.qml"
      test -f "${./matugen/config.toml}"
      test -f "${./matugen/templates/colors.json}"
      test -f "${./matugen/templates/kde/kde-material-you-colors-wrapper.sh}"
      test -f "${./livara/scripts/sync-end4-palette.sh}"
      test -f "${./livara/scripts/sync-livara-themes.sh}"
      test -f "${./livara/assets/fastfetch-cat.png}"
      ${pkgs.bash}/bin/bash -n ${./livara/scripts/sync-end4-palette.sh}
      ${pkgs.bash}/bin/bash -n ${./livara/scripts/sync-livara-themes.sh}
      ${pkgs.bash}/bin/bash -n ${./livara/scripts/open-zen.sh}
      ${pkgs.bash}/bin/bash -n ${./livara/scripts/open-nixos-nvim.sh}
      grep -Fq 'QUICKSHELL_CONFIG_NAME="end4-pC"' "${sources.end4-pc}/scripts/colors/switchwall.sh"
      grep -Fq 'QUICKSHELL_CONFIG_NAME="end4-pC"' "${sources.end4-pc}/scripts/colors/applycolor.sh"
      grep -Fq 'onlinePresets: true' "${sources.end4-pc}/modules/common/Config.qml"
      ! grep -Fq '["dolphin",' "${sources.end4-pc}/modules/ii/bar/AvatarPopup.qml"
      ! grep -Fq '["dolphin",' "${sources.end4-pc}/modules/ii/settings/pages/Profile.qml"
      ! grep -Fq '"kitty", "--hold"' "${sources.end4-pc}/modules/ii/bar/UpdatesCount.qml"
      ! grep -Fq '"kitty", "--hold"' "${sources.end4-pc}/services/DotsUpdater.qml"
      sp_file="$(find "${sources.end4-pc}" -name SettingsPages.qml | head -n1)"
      test -n "$sp_file"
      grep -Fq 'id: "presets"' "$sp_file"
      grep -Fq 'rewrite_paths' ${./scripts/install-presets.sh}
      grep -Fq 'target: "search"' "${sources.end4-pc}/modules/ii/overview/Overview.qml"
      grep -Fq 'target: "wallpaperSelector"' "${sources.end4-pc}/modules/ii/wallpaperSelector/WallpaperSelector.qml"
      grep -Fq 'target: "region"' "${sources.end4-pc}/modules/ii/regionSelector/RegionSelector.qml"
      grep -Fq 'target: "settings"' "${sources.end4-pc}/modules/ii/settings/Settings.qml"
      ${pkgs.bash}/bin/bash -n ${./scripts/install-dotfiles.sh}
      ${pkgs.bash}/bin/bash -n ${./scripts/install-presets.sh}
      ${pkgs.bash}/bin/bash -n ${./scripts/setup-end4-python.sh}
      ${pkgs.bash}/bin/bash -n ${./matugen/templates/kde/kde-material-you-colors-wrapper.sh}
      touch "$out"
    '';
  };
}
