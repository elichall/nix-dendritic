# Remote desktop targets — declares `remoteDesktop.targets.<name>`.
# Producer: hosts (the machines this host connects TO).
# Consumer: programs/remmina.nix (seeded connection profile + launcher entry).
# Contract: modules/_assets/documentation/module-contracts.md C32; decisions.md #73.
{ ... }: {
  flake.modules.homeManager.optionsRemoteDesktop = { lib, ... }: {
    options.remoteDesktop.targets = lib.mkOption {
      default = { };
      description = "RDP hosts this machine connects to, keyed by a short name (used for the profile file and launcher entry).";
      type = lib.types.attrsOf (lib.types.submodule ({ name, ... }: {
        options = {
          address = lib.mkOption {
            type = lib.types.str;
            description = "Host name or IP of the RDP server (e.g. a Tailscale MagicDNS name).";
          };
          port = lib.mkOption {
            type = lib.types.port;
            default = 3389;
            description = "RDP port.";
          };
          user = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "RDP username (the server's RDP credentials, not necessarily the account name). null = Remmina asks.";
          };
          label = lib.mkOption {
            type = lib.types.str;
            default = name;
            description = "Display name in Remmina and the launcher entry (\"Remote: <label>\").";
          };
        };
      }));
    };
  };
}
