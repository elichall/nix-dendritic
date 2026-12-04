# ==========================================================================
# AZAHAR (flatpak org.azahar_emu.Azahar — installed by hand from flathub; 3DS)
# ==========================================================================
# Registry entry (modules/options/flatpakOpt.nix). Works with the flatpak's
# defaults, so there are no overrides yet: this is the slot to put them in
# (overrides / windowRules / mimeTypes) if a quirk shows up. Edit here, not in
# Flatseal (HM owns the override file read-only).
{ ... }: {
  flake.modules.homeManager.flatpakAzahar = { ... }: {
    flatpak.apps."org.azahar_emu.Azahar" = {
      notes = [
        "No overrides needed so far. ROMs/keys/settings live in ~/.var/app/org.azahar_emu.Azahar and are not Nix-managed."
      ];
    };
  };
}
