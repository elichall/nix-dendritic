# ==========================================================================
# NixOS Workstation Host Configuration
# ==========================================================================
# Host wiring map + aspect groups: modules/_assets/documentation/module-contracts.md (§1).
{ inputs, self, ... }: {
  flake.nixosConfigurations.workstation = inputs.nixpkgs.lib.nixosSystem {
    # Central flake pkg definition (unfree predicate for claude-code) — see flake.nix.
    pkgs = self.pkgs.x86_64-linux;
    specialArgs = { inherit inputs; };

    modules = [
      # base identity + machine-specific hardware
      self.modules.nixos.main
      self.modules.nixos.fw13p-hardwareConfig

      # aspect groups (base services + display/wallpaper preset)
      self.modules.nixos.base
      self.modules.nixos.desktop

      # remaining system-level aspects (not grouped)
      self.modules.nixos.cmdLine
      self.modules.nixos.nvim
      self.modules.nixos.rclone
      self.modules.nixos.sandbox
      self.modules.nixos.distrobox

      # cross-module option declarations (host scaffold + shared options)
      self.modules.nixos.options
      {
        host.hostName = "fw13p-nixos";
        host.display.scale = 1.5;
        host.trustedSshKeys = [
          # work-ubuntu-desktop
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAILf1eovOjigEIalWrLJrAgNat4pme9WAIgQEIKD8h7KF 1elijah.hall@gmail.com"
          # work-windows-laptop
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINckAveevwz3fMQyFM9LgDmBg8P1HT0CtG/jOCuYgk0y baylor\elijah_hall1@DRPA-RESH14"
          # t480
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIP7m3i3KyhA2ySpQf9L0i7VqVxCil2np9blYy1ggV69v 1elijah.hall@gmail.com"
          # iPhone (Termius)
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBSE6LTjQ7T6YAAmdwKZMTAy97ZBiGCli6yvwDtv73vO"
        ];
      }

      # pass home-manager as a module to the nixos system configuration
      inputs.home-manager.nixosModules.home-manager

      ({ pkgs, ... }: {
        home-manager = {
          useGlobalPkgs = true;
          useUserPackages = true;
          sharedModules = [
            inputs.noctalia.homeModules.default
          ];

          users.elichall = {
            imports = [
              # user base
              self.modules.homeManager.main

              # cross-module option declarations (must come before feature modules)
              self.modules.homeManager.options

              # aspect groups (dev toolchain + display/wallpaper preset + research)
              self.modules.homeManager.toolbox
              self.modules.homeManager.desktop
              self.modules.homeManager.flatpakGroup
              self.modules.homeManager.researchGroup
              self.modules.homeManager.utils

              # remaining user-level aspects (not grouped)
              self.modules.homeManager.clipboard
              self.modules.homeManager.rclone
              self.modules.homeManager.distrobox
              self.modules.homeManager.fastfetch
              self.modules.homeManager.remmina
            ];

            # RDP backup GUI into the work desktop (GNOME Remote Login over
            # Tailscale). Setup on that machine: user/remote-access.md.
            remoteDesktop.targets.eli = {
              address = "eli.tail918a2f.ts.net";
              label = "eli (work desktop)";
              # user = "<rdp-user>";  # unset -> Remmina asks for username + password
            };
          };
        };
      })
    ];
  };
}
