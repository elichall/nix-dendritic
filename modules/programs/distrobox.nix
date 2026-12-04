# ==========================================================================
# DISTROBOX + PODMAN — throwaway distro containers for apps that need an old
# userland (e.g. BCML wants an Ubuntu-era Python/Qt that current nixpkgs dropped)
# ==========================================================================
# System scale enables rootless Podman (registries, policy, newuidmap); user scale
# installs the distrobox CLI. Container definitions are NOT in Nix: they are
# `distrobox assemble` manifests kept next to the thing they serve (BCML:
# ~/Documents/games/roms/botw/bcml.distrobox.ini). Containers are created by hand
# (`distrobox assemble create --file <manifest>`): they pull images, so they do not
# belong in a switch. Rationale: decisions.md #69. Wired into workstation.nix.
{ ... }: {
  flake.modules.nixos.distrobox = { ... }: {
    virtualisation.podman.enable = true;
  };

  flake.modules.homeManager.distrobox = { pkgs, ... }: {
    # podman itself comes from nixos.distrobox (system scale, Rule 4 scope note).
    home.packages = [ pkgs.distrobox ];
  };
}
