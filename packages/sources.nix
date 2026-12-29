{ pkgs, end4-pc-src }:

{
  end4-pc = pkgs.applyPatches {
    name = "end4-pc-patched";
    src = end4-pc-src.outPath;
    patches = [
      ../patches/end4-pc-nixos.patch
      ../patches/end4-pc-updater.patch
      ../patches/end4-pc-updates.patch
      ../patches/end4-pc-runtime.patch
    ];
  };
}
