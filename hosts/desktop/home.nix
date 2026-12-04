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

  wayland.windowManager.hyprland.settings.config = {
    # 1:1, like windows with enhance pointer precision off
    input.accel_profile = "flat";
    # fullscreen windows only, the super+f maximize does not count
    misc.vrr = 2;
  };
}
