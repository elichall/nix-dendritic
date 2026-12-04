# ==========================================================================
# AZAHAR (flatpak org.azahar_emu.Azahar — installed by hand from flathub; 3DS)
# ==========================================================================
# Registry entry (modules/options/flatpakOpt.nix). Saves live in the games
# folder (one place to back up / carry over): the real data is
# ~/Documents/games/saves/azahar/{sdmc,nand,states} and Home Manager symlinks
# those into the flatpak's data dir. The symlink targets must be visible INSIDE
# the sandbox, so the override grants exactly that folder (read-write) plus the
# ROM folder read-only, and drops the flatpak's default read-only `host`.
# Edit here, not in Flatseal (HM owns the override file read-only).
{ ... }: {
  flake.modules.homeManager.flatpakAzahar =
    { config, lib, ... }:
    let
      games = "${config.home.homeDirectory}/Documents/games";
      saves = "${games}/saves/azahar";
      data = ".var/app/org.azahar_emu.Azahar/data/azahar-emu";
      linked = [ "sdmc" "nand" "states" ];
    in
    {
      flatpak.apps."org.azahar_emu.Azahar" = {
        overrides = ''
          [Context]
          filesystems=!host;~/Documents/games/saves/azahar;~/Documents/games/roms:ro;
        '';

        notes = [
          "sdmc/nand/states are symlinks into ~/Documents/games/saves/azahar (declared in this module); settings/logs stay in ~/.var/app/org.azahar_emu.Azahar."
        ];
      };

      # Real dirs must exist before the first launch or the links dangle.
      home.activation.azaharSaveDirs = lib.hm.dag.entryBefore [ "checkLinkTargets" ] ''
        ${lib.concatMapStringsSep "\n" (d: "mkdir -p '${saves}/${d}'") linked}
      '';

      home.file = lib.genAttrs (map (d: "${data}/${d}") linked) (
        path: { source = config.lib.file.mkOutOfStoreSymlink "${saves}/${baseNameOf path}"; }
      );
    };
}
