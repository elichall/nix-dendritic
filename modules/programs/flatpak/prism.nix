# ==========================================================================
# PRISM LAUNCHER (flatpak org.prismlauncher.PrismLauncher — by hand; Minecraft)
# ==========================================================================
# Registry entry (modules/options/flatpakOpt.nix). Works with the flatpak's
# defaults, so there are no overrides yet: this is the slot to put them in
# (overrides / windowRules / mimeTypes) if a quirk shows up. Edit here, not in
# Flatseal (HM owns the override file read-only).
{ ... }: {
  flake.modules.homeManager.flatpakPrism = { ... }: {
    flatpak.apps."org.prismlauncher.PrismLauncher" = {
      notes = [
        "No overrides needed so far. Instances/accounts/Java settings live in ~/.var/app/org.prismlauncher.PrismLauncher and are not Nix-managed."
      ];
    };
  };
}
