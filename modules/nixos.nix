{ microtex-src }:

{ config, pkgs, lib, ... }:

let
  cfg = config.programs.end4;
in
{
  options.programs.end4 = {
    enable = lib.mkEnableOption "end4-pC desktop integration";

    users = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Users requiring end4-pC hardware access.";
    };
  };

  config = lib.mkIf cfg.enable (lib.mkMerge [
    (import ./system-deps.nix {
      inherit pkgs lib;
    })

    (import ./system-compat.nix {
      inherit config pkgs lib;
    })

    (import ./microtex.nix {
      inherit pkgs microtex-src;
    })

    {
      services.pipewire.enable = lib.mkDefault true;
      services.pipewire.pulse.enable = lib.mkDefault true;
      services.udisks2.enable = lib.mkDefault true;

      fonts.packages = [
        (import ../packages/fonts.nix {
          inherit pkgs;
        })
      ];

      users.users = lib.genAttrs cfg.users (_: {
        extraGroups = [
          "video"
          "i2c"
          "ydotool"
        ];
      });
    }
  ]);
}
