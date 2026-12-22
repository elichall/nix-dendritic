# ==========================================================================
# FLATPAK — registry renderer (hand-installed apps; one module per app)
# ==========================================================================
# Reads `flatpak.apps` (modules/options/flatpakOpt.nix) and writes the files
# Flatseal would: ~/.local/share/flatpak/overrides/global (home isolation for
# every flatpak, `flatpak.globalOverrides`, decisions #71),
# ~/.local/share/flatpak/overrides/<app-id> (HM-owned, read-only
# symlinks — edit in the app's module, not Flatseal) and optional .desktop
# entries. mimeapps and Hyprland rules are rendered by their own modules from the
# same registry. Apps are installed by hand from flathub.
# Contract: modules/_assets/documentation/module-contracts.md; decisions.md #64/#65.
#
# Switch-time checks (warn only, never fail): activation can see runtime state
# that evaluation cannot (what is installed, what exists under ~/Documents), so
# `flatpakChecks` warns about (1) registry apps whose flatpak is not installed and
# (2) `dataDirs` that did not exist (created empty). Output goes to stderr (the
# home-manager-<user> journal) plus a desktop notification when a session bus is
# up. Same pattern as otterDiagnose in otter.nix.
{ ... }: {
  flake.modules.homeManager.flatpak = { config, lib, pkgs, ... }:
    let
      apps = config.flatpak.apps;

      installedChecks = lib.concatMapStringsSep "\n" (id: ''
        if [ ! -d "$HOME/.local/share/flatpak/app/${id}" ] && [ ! -d "/var/lib/flatpak/app/${id}" ]; then
          warn "${id} is in the flatpak registry but is not installed (flatpak install flathub ${id})"
        fi
      '') (lib.attrNames apps);

      dataDirChecks = lib.concatStringsSep "\n" (
        lib.mapAttrsToList (
          id: app:
          lib.concatMapStringsSep "\n" (d: ''
            if [ ! -d ${lib.escapeShellArg d} ]; then
              warn "${id}: data dir ${d} did not exist and was created EMPTY. If this machine should already have data, restore the games folder before launching the app."
              mkdir -p ${lib.escapeShellArg d} || true
            fi
          '') app.dataDirs
        ) apps
      );
    in
    {
      xdg.dataFile =
        lib.optionalAttrs (config.flatpak.globalOverrides != "") {
          "flatpak/overrides/global".text = config.flatpak.globalOverrides;
        }
        // lib.mapAttrs' (
          id: app: lib.nameValuePair "flatpak/overrides/${id}" { text = app.overrides; }
        ) (lib.filterAttrs (_: a: a.overrides != "") apps)
        // lib.mapAttrs' (
          id: app: lib.nameValuePair "applications/${id}.desktop" { text = app.desktopEntry; }
        ) (lib.filterAttrs (_: a: a.desktopEntry != null) apps);

      # Before checkLinkTargets so the real dirs exist when the symlinks go in.
      home.activation.flatpakChecks = lib.hm.dag.entryBefore [ "checkLinkTargets" ] ''
        flatpak_warnings=""
        warn() {
          echo "flatpak registry: warning — $1" >&2
          flatpak_warnings="$flatpak_warnings$1"$'\n'
        }
        ${dataDirChecks}
        ${installedChecks}
        if [ -n "$flatpak_warnings" ]; then
          bus="/run/user/$(id -u)/bus"
          if [ -S "$bus" ]; then
            DBUS_SESSION_BUS_ADDRESS="unix:path=$bus" \
              ${lib.getExe pkgs.libnotify} -u normal "Flatpak registry warnings" "$flatpak_warnings" || true
          fi
        fi
      '';
    };
}
