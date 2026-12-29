{ config, pkgs, lib, ... }:

let
  schemas = pkgs.gsettings-desktop-schemas;
in
{
  programs.dconf.enable = lib.mkDefault true;

  security.polkit = {
    enable = lib.mkDefault true;
    enablePkexecWrapper = lib.mkDefault true;
  };

  environment.systemPackages = with pkgs; [
    sound-theme-freedesktop
  ];

  environment.etc = {
    "end4/gsettings-schemas".source =
      "${schemas}/share/gsettings-schemas/${schemas.name}/glib-2.0/schemas";

    "end4/xkb".source =
      config.services.xserver.xkb.dir;

    "end4/sounds/freedesktop".source =
      "${pkgs.sound-theme-freedesktop}/share/sounds/freedesktop";
  };
}
