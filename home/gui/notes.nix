{ pkgs
, ...
}: {
  home.packages = [
    # obsidian 1.15 crashes on start with electron 45, the 26.11 default - drop the override once it runs on the default
    (pkgs.obsidian.override { electron = pkgs.electron_43; })
  ];
}
