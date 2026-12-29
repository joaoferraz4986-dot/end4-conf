{ pkgs, ... }:

{
  home.packages = with pkgs; [
    # Core runtime & utilities
    curl
    wget
    python3
    procps
    psmisc
    util-linux
    libnotify
    wl-clipboard
    ripgrep
    bc
    cliphist
    jq
    rsync
    yq-go
    unzip

    # Audio, media & capture
    cava
    playerctl
    pavucontrol
    lxqt.pavucontrol-qt
    grim
    slurp
    swappy
    tesseract
    wf-recorder
    ffmpeg
    mpvpaper
    songrec

    # Wayland / shell helpers
    hyprpicker
    hyprsunset
    wtype
    imagemagick
    libqalculate
    translate-shell

    # Python build & GTK runtime libraries
    uv
    pkg-config
    gtk4
    libadwaita
    libsoup_3
    libportal-gtk4
    gobject-introspection
    libsecret

    # Themes, icons & Qt/KDE integration
    adw-gtk3
    darkly
    matugen
    hicolor-icon-theme
    adwaita-icon-theme
    kdePackages.breeze
    kdePackages.breeze-icons
    kdePackages.kdialog
    kdePackages.plasma-workspace
    kdePackages.plasma-integration
    kdePackages.qtstyleplugin-kvantum
    kdePackages.bluedevil
    kdePackages.plasma-nm
    kdePackages.systemsettings
  ];
}
