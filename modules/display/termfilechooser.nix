# ==========================================================================
# TERMINAL FILE CHOOSER PORTAL (yazi as the GUI open/save dialog)
# ==========================================================================
# xdg-desktop-portal-termfilechooser answers the FileChooser portal by
# launching a terminal file manager, so GUI apps (the Firefox flatpak, which
# always asks the portal) get yazi for uploads/saves. System scale registers
# the backend + routes Hyprland's FileChooser to it; user scale supplies its
# config. The dialog runs under app-id `termfilechooser` (see the float rule
# in hyprland.nix). Choosing nothing / quitting yazi cancels the dialog.
# Terminal: passed via config `env=TERMCMD` (decisions.md #68), NOT the wrapper.
{ ... }: {
  flake.modules.nixos.termfilechooser = { pkgs, ... }: {
    xdg.portal = {
      extraPortals = [ pkgs.xdg-desktop-portal-termfilechooser ];
      # attr name must be lowercase (see display.nix)
      config.hyprland."org.freedesktop.impl.portal.FileChooser" = [ "termfilechooser" ];
    };
  };

  flake.modules.homeManager.termfilechooser =
    { config, pkgs, lib, ... }:
    let
      portal = pkgs.xdg-desktop-portal-termfilechooser;
      # The portal is dbus-activated (no login-shell PATH), so pin yazi here,
      # then defer to the packaged wrapper. The terminal is NOT set here: in
      # >= 1.5 the daemon expands $TERMCMD itself and hands it to the wrapper
      # as argv, so it must come from the config `env=` key below (a TERMCMD
      # export inside the wrapper is ignored; the daemon falls back to kitty).
      wrapper = pkgs.writeShellScript "termfilechooser-yazi" ''
        export PATH=${lib.makeBinPath [ pkgs.yazi ]}:$PATH
        exec ${portal}/share/xdg-desktop-portal-termfilechooser/yazi-wrapper.sh "$@"
      '';
    in
    {
      home.packages = [
        pkgs.yazi # wrapper dependency (Rule 4)
        portal
      ];

      xdg.configFile."xdg-desktop-portal-termfilechooser/config".text = ''
        [filechooser]
        cmd=${wrapper}
        env=TERMCMD=${config.terminal.execClass config.fileChooser.class ""}
        default_dir=$HOME
        open_mode=suggested
        save_mode=suggested
      '';
    };
}
