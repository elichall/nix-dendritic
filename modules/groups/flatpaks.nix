# ==========================================================================
# FLATPAK GROUPS — hand-installed flatpak apps, by category
# ==========================================================================
# One module per app lives in modules/programs/flatpak/. This file only groups
# them: each subgroup can be attached to a host on its own, and `flatpakGroup`
# is the core stack (all subgroups). Importing an app's module is what pulls its
# quirks into mimeapps, Hyprland and flatpak overrides.
#
# Put each app in exactly ONE subgroup. Never import an app both directly and via
# a group (or via two groups): the registry's `lines` options concatenate and
# the text would double. New category -> new subgroup below + add it to
# `flatpakGroup`.
{ self, ... }:
let
  m = self.modules.homeManager;
in
{
  flake.modules.homeManager = {
    flatpakEngineering = {
      imports = [
        m.flatpakFreecad
        m.flatpakParaview
      ];
    };

    flatpakGames = {
      imports = [
        m.flatpakSteam
        m.flatpakAres
        m.flatpakAzahar
        m.flatpakPrism
      ];
    };

    # Future: OBS and other media apps go here.
    flatpakMedia = {
      imports = [ ];
    };

    flatpakOffice = {
      imports = [
        m.flatpakOnlyoffice
        m.flatpakZotero
      ];
    };

    # Core stack: every subgroup. Wired in workstation.nix.
    flatpakGroup = {
      imports = [
        m.flatpakEngineering
        m.flatpakGames
        m.flatpakMedia
        m.flatpakOffice
      ];
    };
  };
}
