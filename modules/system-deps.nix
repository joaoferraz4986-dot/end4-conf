{ pkgs, lib, ... }:

{
  security.polkit.enable = lib.mkDefault true;

  services = {
    upower.enable = lib.mkDefault true;
    gnome.gnome-keyring.enable = lib.mkDefault true;
    pipewire.wireplumber.enable = lib.mkDefault true;
    geoclue2.enable = lib.mkDefault true;
  };

  hardware.i2c.enable = lib.mkDefault true;

  boot.kernelModules = [
    "uinput"
  ];

  programs.ydotool.enable = lib.mkDefault true;

  environment.systemPackages = with pkgs; [
    brightnessctl
    ddcutil
    libnotify
    libdbusmenu-gtk3
    glib
    gsettings-desktop-schemas
    xdg-user-dirs
    kdePackages.kconfig
    kdePackages.kcmutils
  ];

  fonts = {
    fontconfig.enable = lib.mkDefault true;

    packages = with pkgs; [
      nerd-fonts.jetbrains-mono
      material-symbols
      rubik
      readexpro
      twemoji-color-font
      noto-fonts
    ];
  };
}
