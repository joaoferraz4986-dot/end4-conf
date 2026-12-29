{ pkgs, sources }:

pkgs.writeShellScriptBin "end4-install" ''
  export PATH="${pkgs.lib.makeBinPath [
    pkgs.coreutils
    pkgs.findutils
    pkgs.matugen
    pkgs.jq
  ]}:$PATH"

  exec ${pkgs.bash}/bin/bash \
    ${../scripts/install-dotfiles.sh} \
    "${sources.end4-pc}" \
    "${../matugen}" \
    "$@"
''
