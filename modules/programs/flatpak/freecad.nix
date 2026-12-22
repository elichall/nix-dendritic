# ==========================================================================
# FREECAD (flatpak org.freecad.FreeCAD — installed by hand)
# ==========================================================================
# Registry entry (modules/options/flatpakOpt.nix). The flatpak pins
# QT_QPA_PLATFORM=xcb (blurry under fractional scaling): override to native
# Wayland. If the 3D viewport misbehaves, fall back to Xwayland +
# QT_SCALE_FACTOR (decisions.md #64).
# Filesystem: the flatpak's `host` is stripped globally (#71); it gets
# `flatpak.sharedDirs` back for opening/saving models.
{ ... }: {
  flake.modules.homeManager.flatpakFreecad = { config, lib, ... }: {
    flatpak.apps."org.freecad.FreeCAD" = {
      overrides = ''
        [Context]
        sockets=wayland;!x11;!fallback-x11;
        filesystems=${lib.concatMapStrings (d: "${d};") config.flatpak.sharedDirs}

        [Environment]
        QT_QPA_PLATFORM=wayland
      '';

      mimeTypes = [ "model/step" ];
    };
  };
}
