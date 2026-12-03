{ config
, lib
, ...
}:
let
  # the catppuccin palette as hex, the same source the ports render from (theme.nix)
  palette = (lib.importJSON "${config.catppuccin.sources.palette}/palette.json").${config.catppuccin.flavor}.colors;
  c = name: palette.${name}.hex;
  accent = c config.catppuccin.accent;
in
{
  # the catppuccin port still writes authorColors at its old place, lazygit 0.66 wants to migrate it and cannot in the store
  catppuccin.lazygit.enable = false;

  programs.lazygit = {
    enable = true;
    settings.gui.theme = {
      activeBorderColor = [ accent "bold" ];
      inactiveBorderColor = [ (c "subtext0") ];
      searchingActiveBorderColor = [ (c "yellow") ];
      optionsTextColor = [ (c "blue") ];
      selectedLineBgColor = [ (c "surface0") ];
      inactiveViewSelectedLineBgColor = [ (c "overlay0") ];
      cherryPickedCommitFgColor = [ accent ];
      cherryPickedCommitBgColor = [ (c "surface1") ];
      markedBaseCommitFgColor = [ (c "blue") ];
      markedBaseCommitBgColor = [ (c "yellow") ];
      unstagedChangesColor = [ (c "red") ];
      defaultFgColor = [ (c "text") ];
      authorColors."*" = accent;
    };
  };
}
