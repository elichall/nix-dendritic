# ==========================================================================
# KERNEL TEST SPECIALISATION — optional boot entry with the newest mainline kernel
# ==========================================================================
# Adds a second systemd-boot entry ("... Specialisation newKernel") running
# `linuxPackages_latest`; the default entry stays on nixpkgs' default (LTS) kernel.
# Purpose: test whether a newer kernel/`xe` driver fixes the Panther Lake (Arc B390)
# GPU hangs in Cemu. Delete this module (and its line in workstation.nix) when done.
# Rationale + how to evaluate: decisions.md #70. Wired into workstation.nix.
{ ... }: {
  flake.modules.nixos.kernelTest = { pkgs, ... }: {
    specialisation.newKernel.configuration = {
      boot.kernelPackages = pkgs.linuxPackages_latest;
    };
  };
}
