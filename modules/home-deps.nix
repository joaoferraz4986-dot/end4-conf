{ pkgs, ... }:

{
  home.packages = with pkgs; [
    matugen
    cava
    bc
    cliphist
    jq
    rsync
    yq-go
    grim
    slurp
    swappy
    tesseract
    wf-recorder
    hyprpicker
    playerctl
    wl-clipboard
    libnotify
    kdePackages.kdialog
    kdePackages.plasma-workspace
    kdePackages.breeze
    kdePackages.breeze-icons
    adw-gtk3
    darkly
    python3
    curl
    wget
    psmisc
    procps
    util-linux
    ripgrep
  ];
}
