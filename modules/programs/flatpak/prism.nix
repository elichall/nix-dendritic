# ==========================================================================
# PRISM LAUNCHER (flatpak org.prismlauncher.PrismLauncher — by hand; Minecraft)
# ==========================================================================
# Registry entry (modules/options/flatpakOpt.nix). Instances (worlds, mods,
# configs) live in the games folder: the real data is
# ~/Documents/games/saves/minecraft/instances and Home Manager symlinks it into
# the flatpak's data dir. The override grants exactly that folder (read-write)
# so the link resolves inside the sandbox; the flatpak's other defaults stay.
# Edit here, not in Flatseal (HM owns the override file read-only).
{ ... }: {
  flake.modules.homeManager.flatpakPrism =
    { config, lib, ... }:
    let
      saves = "${config.home.homeDirectory}/Documents/games/saves/minecraft";
      data = ".var/app/org.prismlauncher.PrismLauncher/data/PrismLauncher";
    in
    {
      flatpak.apps."org.prismlauncher.PrismLauncher" = {
        overrides = ''
          [Context]
          filesystems=~/Documents/games/saves/minecraft;
        '';

        notes = [
          "instances is a symlink into ~/Documents/games/saves/minecraft/instances (declared in this module); accounts/Java/cache stay in ~/.var/app/org.prismlauncher.PrismLauncher."
        ];
      };

      home.activation.prismSaveDirs = lib.hm.dag.entryBefore [ "checkLinkTargets" ] ''
        mkdir -p '${saves}/instances'
      '';

      home.file."${data}/instances".source =
        config.lib.file.mkOutOfStoreSymlink "${saves}/instances";
    };
}
