# File chooser identity — the ONE place the yazi "file chooser" window is defined.
# Consumed by termfilechooser.nix (portal dialog), hyprland.nix (Super+E bind +
# float/center/size window rule). Change class/size here and all three follow.
{ lib, ... }: {
  flake.modules.homeManager.optionsFileChooser = { ... }: {
    options.fileChooser = {
      class = lib.mkOption {
        type = lib.types.str;
        default = "termfilechooser";
        description = "Terminal app-id/class of the yazi file chooser window (portal dialog and Super+E).";
      };
      size = lib.mkOption {
        type = lib.types.listOf lib.types.int;
        default = [ 1000 650 ];
        description = "Window size { width, height } the Hyprland rule gives the file chooser.";
      };
    };
  };
}
