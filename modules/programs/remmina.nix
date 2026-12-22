# ==========================================================================
# REMMINA (RDP client) — connects to `remoteDesktop.targets`
# ==========================================================================
# Wayland-native GTK client with GUI credential/certificate dialogs (works
# from the launcher). nixpkgs' FreeRDP has no SDL client (xfreerdp = X11 only,
# blurry under fractional scaling, terminal-only prompts). decisions.md #73.
# Profiles (~/.local/share/remmina/<name>.remmina) are APP-OWNED: Remmina
# rewrites them, so they are seeded once (only if missing), never linked
# read-only. Change a seeded value in the flake -> delete the file to re-seed.
# Contract: modules/_assets/documentation/module-contracts.md C32.
{ ... }: {
  flake.modules.homeManager.remmina = { config, lib, pkgs, ... }:
    let
      targets = config.remoteDesktop.targets;
      dir = "${config.xdg.dataHome}/remmina";
      profilePath = name: "${dir}/${name}.remmina";

      seed = name: t: pkgs.writeText "${name}.remmina" (lib.generators.toINI { } {
        remmina = {
          name = t.label;
          group = "nix";
          protocol = "RDP";
          server = "${t.address}:${toString t.port}";
        } // lib.optionalAttrs (t.user != null) { username = t.user; };
      });
    in
    {
      home.packages = [ pkgs.remmina ];

      home.activation.remminaProfiles = lib.hm.dag.entryAfter [ "writeBoundary" ] (
        ''
          run mkdir -p ${lib.escapeShellArg dir}
        ''
        + lib.concatStrings (lib.mapAttrsToList (name: t: ''
          if [ ! -e ${lib.escapeShellArg (profilePath name)} ]; then
            run install -m 600 ${seed name t} ${lib.escapeShellArg (profilePath name)}
          fi
        '') targets)
      );

      xdg.desktopEntries = lib.mapAttrs' (name: t: lib.nameValuePair "remmina-${name}" {
        name = "Remote: ${t.label}";
        comment = "RDP to ${t.address}";
        exec = "remmina -c ${profilePath name}";
        icon = "org.remmina.Remmina";
        categories = [ "Network" "RemoteAccess" ];
        terminal = false;
      }) targets;
    };
}
