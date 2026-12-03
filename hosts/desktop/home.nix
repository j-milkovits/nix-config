{ pkgs
, ...
}: {
  imports = [
    ../../home/profiles/gui.nix
  ];

  # btop reads the nvidia gpu through the driver's library, cudaSupport adds its path
  programs.btop = {
    package = pkgs.btop.override { cudaSupport = true; };
    settings.shown_boxes = "cpu mem net proc gpu0";
  };
}
