# ==========================================================================
# Linux Host Configuration (standalone Home Manager — non-NixOS, headless)
# ==========================================================================
# Template host: clone the repo onto a foreign-distro machine and activate.
# Toolbox-parity userland (shell/git/tmux/nvim/yazi/opencode) + opencode; no
# theming, no display stack. Cross-platform plan:
# modules/_assets/plans/wsl-linux-hosts.md (D2/D7/D9).
{ inputs, self, ... }: {
  flake.homeConfigurations.work = inputs.home-manager.lib.homeManagerConfiguration {
    pkgs = self.pkgs.x86_64-linux;

    modules = [
      # cross-module option declarations (host scaffold + shared options)
      self.modules.homeManager.options

      # aspect groups (dev toolchain + utilities)
      self.modules.homeManager.toolbox
      self.modules.homeManager.research

      # remaining aspects (not grouped)
      self.modules.homeManager.clipboard
      self.modules.homeManager.mimeDefaults
      self.modules.homeManager.rclone
      self.modules.homeManager.fastfetch
      self.modules.homeManager.initProject
      self.modules.homeManager.network

      # hand-installed flatpaks (registry, C30): FreeCAD/ParaView + OnlyOffice/Zotero.
      # Home isolation is the registry default (flatpak.globalOverrides, #71).
      self.modules.homeManager.flatpakEngineering
      self.modules.homeManager.flatpakOffice

      # standalone base identity — inline (plan D9): homeManager.main
      # assumes a graphical NixOS session
      ({ pkgs, config, ... }: {
        # identity flows from the host scaffold (C28 consumer)
        host.identity.username = "eli";

        home.username = config.host.identity.username;
        home.homeDirectory = "/home/${config.host.identity.username}";
        home.stateVersion = "26.05";

        host.isNixos = false; # foreign distro → genericLinux behavior below
        host.trustedSshKeys = [
          # t480
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIP7m3i3KyhA2ySpQf9L0i7VqVxCil2np9blYy1ggV69v 1elijah.hall@gmail.com"
          # windows laptop
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINckAveevwz3fMQyFM9LgDmBg8P1HT0CtG/jOCuYgk0y baylor\elijah_hall1@DRPA-RESH14"
          # iPhone (Termius)
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBSE6LTjQ7T6YAAmdwKZMTAy97ZBiGCli6yvwDtv73vO"
          # fw13p
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIORplBtmIMTcovh7B5IpCWIzFMqk4nygxiGVC/MY4Q6F fw13p-nixos"
        ];

        # Folders flatpaks that open user files may see (replaces the default
        # list, so it is restated): + solver runs and the 8TB data drive.
        flatpak.sharedDirs = [
          "~/Documents"
          "~/Downloads"
          "~/Pictures"
          "~/Projects"
          "~/SPHriction3D"
          "/mnt/data_hdd"
        ];

        targets.genericLinux.enable = true;

        # GUI session PATH (decisions #72): Ubuntu 26.04's Wayland-only GNOME
        # never sources /etc/profile.d/nix.sh, so apps launched from GNOME
        # (Super+T -> kitty -> tmux server -> plugin scripts) could not find Nix
        # binaries. environment.d is read by systemd --user, which GNOME uses.
        # NOT systemd.user.sessionVariables: that writes 10-home-manager.conf, and
        # Ubuntu's /etc/environment (read as 99-environment.conf) resets PATH after
        # it. 99-nix-path.conf sorts after it. Takes effect after the next login.
        xdg.configFile."environment.d/99-nix-path.conf".text = ''
          PATH=${config.home.profileDirectory}/bin:/nix/var/nix/profiles/default/bin:$PATH
        '';
        fonts.fontconfig.enable = true;
        # HM has no fonts.packages — user-scale fonts live in
        # home.packages; fontconfig picks them up from there.
        home.packages = with pkgs; [
          nerd-fonts.jetbrains-mono
          noto-fonts
        ];
      })
    ];
  };
}
