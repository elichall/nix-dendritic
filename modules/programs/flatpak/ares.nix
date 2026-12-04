# ==========================================================================
# ARES (flatpak dev.ares.ares — installed by hand from flathub)
# ==========================================================================
# Registry entry (modules/options/flatpakOpt.nix). Ares picks games through a
# GTK file dialog, which inside the sandbox goes to the FileChooser portal
# (answered by termfilechooser/yazi, modules/display/termfilechooser.nix).
# GTK_USE_PORTAL=1 forces that path. Wayland is deliberately NOT forced: ares'
# video viewport embeds via an X11 window id, so it stays on Xwayland.
# GDK_DPI_SCALE=1.5 matches the 1.5x monitor scale for the menus/text only (Xwayland
# runs unscaled, force_zero_scaling); raise/lower it to taste.
# Filesystem: `host` is dropped; only ~/Documents/games (roms + firmware) is
# granted, read-write because ares writes saves next to the ROM. Devices are
# narrowed to input+dri (controllers, GPU). Edit here, not in Flatseal.
{ ... }: {
  flake.modules.homeManager.flatpakAres = { ... }: {
    flatpak.apps."dev.ares.ares" = {
      overrides = ''
        [Context]
        devices=input;dri;
        filesystems=~/Documents/games;!host;

        [Environment]
        GTK_USE_PORTAL=1
        GDK_DPI_SCALE=1.5
      '';

      # Ares' dialogs (Configuration, etc.) are floating windows that Xwayland
      # places at the screen corner (e.g. [0,855]). Its dropdown/popup menus are
      # ALSO floating windows of class Ares, but always titled exactly "ares"
      # (the main window is tiled, "ares v148"). Centering those would yank the
      # menus off their anchor, so match floating windows whose title is anything
      # BUT exactly "ares". RE2 has no lookahead, hence the spelled-out regex.
      windowRules = [
        {
          name = "ares_dialogs";
          match = {
            class = "^Ares$";
            float = true;
            title = "^([^a].*|a([^r].*)?|ar([^e].*)?|are([^s].*)?|ares.+)$";
          };
          center = true;
        }
      ];

      notes = [
        "Game dialog is the termfilechooser (yazi) portal; first-run settings/firmware paths live in ~/.var/app/dev.ares.ares and are not Nix-managed."
      ];
    };
  };
}
