{ pkgs }:

pkgs.writeShellScriptBin "end4-install-presets" ''
  export PATH="${pkgs.lib.makeBinPath [
    pkgs.coreutils
    pkgs.curl
    pkgs.python3
  ]}:$PATH"

  exec ${pkgs.bash}/bin/bash \
    ${../scripts/install-presets.sh} \
    "$@"
''
