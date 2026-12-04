# ==========================================================================
# PRISM LAUNCHER (flatpak org.prismlauncher.PrismLauncher — by hand; Minecraft)
# ==========================================================================
# Registry entry (modules/options/flatpakOpt.nix). Instances (worlds, mods,
# configs) live in the games folder: the real data is
# ~/Documents/games/saves/minecraft/instances and Home Manager symlinks it into
# the flatpak's data dir. The override grants exactly that folder (read-write)
# so the link resolves inside the sandbox; the flatpak's other defaults stay.
# Edit here, not in Flatseal (HM owns the override file read-only).
#
# DEEP STORAGE (not automated): the live instances folder is deliberately kept
# whole (worlds + mod jars + caches). For long-term archives use Prism's own
# export (right-click instance -> Export Instance -> Modrinth .mrpack or
# CurseForge .zip; pick which files to include): it records the Minecraft/loader
# versions and mod references (hash + download link) without keeping the jars.
# Worlds: confirm the export dialog includes `saves`, or archive the world folder
# separately. For a modded world you care about long-term, also keep the jars
# (small next to the world): mods can vanish from Modrinth, and a missing mod
# makes Minecraft delete its blocks/items on the next load.
# What matters for a world: whole saves/<world> folder (skip session.lock),
# mmc-pack.json + instance.cfg (exact MC + loader versions), config/, options.txt.
# Regenerable, skip: .fabric/, logs/, crash-reports/, usercache.json, downloads/.
# Never open a long-term backup in a newer Minecraft version without a copy
# (worlds upgrade forward only).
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
