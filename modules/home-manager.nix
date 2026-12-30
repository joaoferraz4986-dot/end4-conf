{
  quickshell,
  breeze-plus-src,
  end4-pc-src,
  flakeSource,
}:

{ config, pkgs, lib, ... }:

let
  cfg = config.programs.end4;

  sources = import ../packages/sources.nix {
    inherit pkgs end4-pc-src;
  };

  installer = import ../packages/install.nix {
    inherit pkgs sources;
  };

  presetsInstaller = import ../packages/install-presets.nix {
    inherit pkgs;
  };

  pythonSetup = import ../packages/python-setup.nix {
    inherit pkgs flakeSource;
  };

  updater = pkgs.writeShellScriptBin "end4-update" ''
    exec ${pkgs.bash}/bin/bash -c \
      ${lib.escapeShellArg cfg.updateCommand}
  '';

  startEnd4 = pkgs.writeShellApplication {
    name = "livara-start-end4";
    runtimeInputs = [ pkgs.util-linux ];
    text = ''
      exec flock -n "''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/end4-livara.lock" end4-run qs -c end4-pC
    '';
  };

  end4Ctl = pkgs.writeShellScriptBin "end4-ctl" ''
    exec end4-run qs -c end4-pC ipc call "$@"
  '';
in
{
  options.programs.end4 = {
    enable = lib.mkEnableOption "end4-pC user environment";

    installDotfiles = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Initialize ~/.config/quickshell/end4-pC when missing.";
    };

    updateCommand = lib.mkOption {
      type = lib.types.str;
      default = "cd ~/.config/nix-conf && ./install.sh";
      description = "Command executed by the update button.";
    };
  };

  config = lib.mkIf cfg.enable (lib.mkMerge [
    (import ./home-deps.nix {
      inherit pkgs;
    })

    (import ./home-extra.nix {
      inherit pkgs breeze-plus-src;
    })

    (import ./home-runtime.nix {
      inherit pkgs lib;
    })

    (import ./quickshell.nix {
      inherit pkgs quickshell;
    })

    (import ./livara-support.nix {
      inherit config lib pkgs;
      shellName = "end4-pC";
    })

    {
      home.packages = [
        updater
        installer
        presetsInstaller
        pythonSetup
        startEnd4
        end4Ctl
      ];

      home.activation.installEnd4 =
        lib.mkIf cfg.installDotfiles (
          lib.hm.dag.entryAfter
            [ "writeBoundary" "linkGeneration" ] ''
              run ${pkgs.coreutils}/bin/env \
                XDG_CONFIG_HOME=${lib.escapeShellArg config.xdg.configHome} \
                XDG_STATE_HOME=${lib.escapeShellArg config.xdg.stateHome} \
                ${installer}/bin/end4-install
            ''
        );
    }
  ]);
}
