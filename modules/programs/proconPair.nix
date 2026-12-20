# ==========================================================================
# PAIR-PROCON — reliable Switch Pro Controller pairing over Bluetooth
# ==========================================================================
# Why: a controller sync wipes the controller's link key, but bluez keeps the
# old bond -> `Permission denied (13)` on connect. GUIs (noctalia) just try to
# connect the saved device, so they never recover. This clears the stale bond
# first, then scans/pairs/trusts/connects inside the short advertising window.
# Usage: pair-procon [device-name-substring]   (default "Pro Controller")
# Bluetooth itself (bluez, powerOnBoot) is owned by nixos.hardware.
{ ... }: {
  flake.modules.homeManager.proconPair = { pkgs, ... }: {
    home.packages = [
      (pkgs.writeShellApplication {
        name = "pair-procon";
        runtimeInputs = [ pkgs.bluez pkgs.coreutils pkgs.gawk ];
        text = ''
          name="''${1:-Pro Controller}"

          find_mac() {
            bluetoothctl devices | awk -v n="$name" 'index($0, n) { print $2; exit }'
          }

          # 1. drop any stale bond
          while mac=$(find_mac) && [ -n "$mac" ]; do
            bluetoothctl remove "$mac" >/dev/null
          done
          bluetoothctl power on >/dev/null

          # 2. scan until the controller advertises
          bluetoothctl --timeout 90 scan on >/dev/null &
          scan=$!
          trap 'kill "$scan" 2>/dev/null || true' EXIT

          echo ">> Hold the sync button on the controller until the LEDs sweep..."
          mac=""
          for _ in $(seq 60); do
            mac=$(find_mac)
            [ -n "$mac" ] && break
            sleep 1
          done
          if [ -z "$mac" ]; then
            echo "!! '$name' not seen after 60s" >&2
            exit 1
          fi

          # 3. pair, trust, connect (retry; the window is short)
          for _ in 1 2 3; do
            if bluetoothctl pair "$mac" && bluetoothctl trust "$mac" \
               && bluetoothctl connect "$mac"; then
              echo ">> connected: $mac"
              exit 0
            fi
            sleep 2
          done
          echo "!! pairing failed after 3 attempts" >&2
          exit 1
        '';
      })
    ];
  };
}
