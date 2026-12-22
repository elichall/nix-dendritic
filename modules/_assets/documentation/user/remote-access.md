# Remote Access — Ubuntu Work Desktop (`eli`)

How the work desktop comes back on its own after a power cut and stays
reachable over SSH (primary) and RDP (backup GUI), without anyone at the desk.
Everything here is **manual system setup on Ubuntu 26.04**: the flake's `work`
host is standalone Home Manager and cannot own system services, PAM, sshd,
firewall or firmware. The Nix-managed parts are the GUI session PATH
(decisions #72, `hosts/derivations/work.nix`) and the client on the laptop
(`homeManager.remmina`, C32).

Machine: Gigabyte B550 AORUS ELITE V2 (BIOS F14), RTX 3090, LUKS root on NVMe,
Wi-Fi PEAP (USB adapter), Tailscale name `eli.tail918a2f.ts.net`.

## The chain (every link must work unattended)

| # | Link | How | Verify |
|---|---|---|---|
| 1 | Power on when power returns | BIOS **Settings → Platform Power → AC BACK → Always On**; keep **ErP disabled** | Pull the plug, plug back in: it boots |
| 2 | Disk unlock | TPM2 auto-unlock (systemd-cryptenroll, dracut) — passphrase kept as fallback | Boots past LUKS with no prompt |
| 3 | Network before login | Wi-Fi connection stored system-wide (`802-1x.password-flags` = 0) | `nmcli -g 802-1x.password-flags con show "AIRBEAR WPA2"` → `0` |
| 4 | Never sleep | Sleep targets masked (login screen would otherwise suspend after ~15–20 min) | see §1 |
| 5 | Tailnet | `tailscaled` system service | `tailscale status`; key expiry disabled (§2) |
| 6 | SSH | OpenSSH, key-only (+ optional TOTP) | §3 |
| 7 | Backup GUI | GNOME Remote Login (RDP at the login screen, no auto-login) | §4 |

Wake-on-LAN would also cover "someone shut it down", but needs Ethernet
(`eno1`, r8169); the USB Wi-Fi adapter cannot wake the machine.

## 1. Never sleep

```bash
sudo systemctl mask sleep.target suspend.target hibernate.target hybrid-sleep.target suspend-then-hibernate.target
systemctl is-enabled sleep.target suspend.target hibernate.target hybrid-sleep.target suspend-then-hibernate.target   # all "masked"
```

Type the unit names with spaces between them — a missing space masks a
nonexistent unit (`suspend.targethibernate.target`) and leaves the real ones
active. Undo a bogus mask with `sudo systemctl unmask <name>`.

## 2. Tailscale

```bash
curl -fsSL https://tailscale.com/install.sh | sh
sudo tailscale up            # no --ssh: the real sshd must answer (TOTP depends on it)
```

In the Tailscale admin console: **disable key expiry** for this machine, or
it drops off the tailnet after ~180 days (while you are away).

## 3. SSH

Install `openssh-server` (socket-activated: restart `ssh.socket`, not `ssh`).
Drop-ins in `/etc/ssh/sshd_config.d/` are included at the TOP of
`sshd_config`, and sshd keeps the FIRST value of each setting — so put
settings in drop-ins, never append them to the bottom of `sshd_config`.

```bash
echo 'PasswordAuthentication no' | sudo tee /etc/ssh/sshd_config.d/10-keys-only.conf
sudo sshd -t && sudo systemctl restart ssh.socket
```

Optional TOTP second factor (in use here): `google-authenticator-non-nixos.md`.
Its §4 lines go in a drop-in (`/etc/ssh/sshd_config.d/20-totp.conf`) or by
editing the existing `KbdInteractiveAuthentication no` line of `sshd_config`
IN PLACE (current setup: line 85 → `yes`, `AuthenticationMethods` on line 65).
`UsePAM yes` alone is not enough: the code is only requested via
keyboard-interactive, and `AuthenticationMethods publickey,keyboard-interactive`
is what requires both. Never enable keyboard-interactive without that line —
with `common-auth` commented out, keyboard-interactive alone would log in with
a TOTP code and no key. Finish with the runbook's step 6 (drop `nullok`).

Check the effective config: `sudo sshd -T | grep -E '^(usepam|passwordauthentication|kbdinteractiveauthentication|authenticationmethods) '`.

Firewall — SSH and RDP only over the tailnet. Ubuntu ships ufw **disabled**
(`systemctl is-active ufw` says "active" even then: that is only the unit that
loads the rules; `sudo ufw status` is the real state). Without it, sshd and
gnome-remote-desktop listen on every interface, i.e. the campus Wi-Fi too.

```bash
sudo ufw allow in on tailscale0 to any port 22 proto tcp
sudo ufw allow in on tailscale0 to any port 3389 proto tcp
sudo ufw allow 41641/udp          # optional: Tailscale direct connections
sudo ufw default deny incoming
sudo ufw default allow outgoing
sudo ufw enable                   # drops SSH sessions that came in over the LAN, not tailscale0
sudo ufw status verbose           # Status: active, Default: deny (incoming)
```

### After a reinstall: keep the host identity

A fresh install generates new `/etc/ssh/ssh_host_*` keys, so every client
(fw13p, t480, iPhone, Windows laptop) warns "REMOTE HOST IDENTIFICATION HAS
CHANGED" — that is the host key, not your user key. Restore the old keys from
the migration archive before accepting the new ones anywhere:

```bash
mkdir -p ~/restore-etc && cd ~/restore-etc
sudo tar -xzf /mnt/data_hdd/migration/etc-root.tar.gz etc/ssh
sudo cp -a etc/ssh/ssh_host_* /etc/ssh/
sudo systemctl restart ssh.socket
cd ~ && sudo rm -rf ~/restore-etc
```

(Alternative per client: `ssh-keygen -R eli; ssh-keygen -R eli.tail918a2f.ts.net`
and accept the new key after comparing `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`.)

## 4. GNOME Remote Login (backup GUI)

RDP straight to the GNOME login screen; logging in starts a remote-only
session, so no auto-login is needed. Meant as a backup for "SSH is not enough",
not for low-latency work.

**At the desk:** Settings → System → Remote Desktop → **Remote Login** → on;
set an RDP username + password (separate from the account login); note the
TLS fingerprint. Settings generates the certificate and enables the service.

**Over SSH (no Settings):**

```bash
sudo apt install winpr3-utils
sudo -u gnome-remote-desktop winpr-makecert3 -silent -rdp -path /var/lib/gnome-remote-desktop rdp-tls
sudo grdctl --system rdp set-tls-key  /var/lib/gnome-remote-desktop/rdp-tls.key
sudo grdctl --system rdp set-tls-cert /var/lib/gnome-remote-desktop/rdp-tls.crt
sudo grdctl --system rdp set-credentials        # omit args if it prompts (keeps the password out of history)
sudo grdctl --system rdp enable
sudo systemctl enable --now gnome-remote-desktop.service
sudo grdctl --system status                     # RDP enabled, cert + fingerprint present
```

Notes:
- **Restart the daemon after setting credentials**
  (`sudo systemctl restart gnome-remote-desktop`). The TPM is not available to
  it ("Init TPM credentials failed ... using GKeyFile as fallback" — harmless),
  so credentials live in a file the running daemon does not reload: a daemon
  started before Settings saved them keeps logging
  `[RDP] Credentials are not set, denying client`, and the client only shows
  "cannot connect". `journalctl -u gnome-remote-desktop -f` shows the reason.
- Leave user-level **Desktop Sharing** off (it shares an existing session and
  also wants port 3389).
- Log out at the desk before leaving; a local `eli` session can get in the way
  of a remote login.
- `gpuq` holds queued jobs while any non-gpuq process is on the GPU
  (`foreign_check`). If the RDP session uses the GPU encoder it shows up there —
  check `nvidia-smi` during the first session.

## 5. Client (fw13p, Nix-managed)

`homeManager.remmina` with `remoteDesktop.targets.eli` (workstation.nix): launcher
entry **Remote: eli (work desktop)**. First connect: compare the certificate
fingerprint with `sudo grdctl --system status`, then log in at the GNOME login
screen with the account password. The profile
`~/.local/share/remmina/eli.remmina` is Remmina's own file after the first seed
(delete it to re-seed from the flake). Quick test without the module:
`nix run nixpkgs#freerdp -- /v:eli.tail918a2f.ts.net /u:<rdp-user> /dynamic-resolution`.

## 6. End-to-end test (passed 2026-12-22)

After changing BIOS settings, boot once at the desk and confirm the disk still
unlocks without a passphrase: firmware changes can alter the TPM measurements
(re-enroll with `systemd-cryptenroll` if it prompts). Then log out locally,
pull the power cord, plug it back in, walk away. From another device:
`tailscale ping eli` → `ssh eli` → Remote: eli (RDP). That exercises
power-on → TPM unlock → Wi-Fi → Tailscale → SSH → Remote Login.
