# Skill: Flatpak App Registry

## Purpose
How hand-installed flatpak apps (installed with `flatpak install flathub <id>`)
get their settings into the config without hard references in shared modules.
Contract: `module-contracts.md` C30; rationale: `decisions.md` #65.

## Layout
- `modules/options/flatpakOpt.nix` — declares `flatpak.apps.<app-id>`.
- `modules/programs/flatpak/flatpak.nix` — renderer (override files, .desktop).
- `modules/programs/flatpak/<app>.nix` — ONE module per app (`homeManager.flatpak<App>`).
- `modules/groups/flatpaks.nix` — category subgroups (`flatpakEngineering`, `flatpakGames`,
  `flatpakMedia`, `flatpakOffice`) + `flatpakGroup` (core stack = all subgroups).
- Consumers (never name an app): `system/mime.nix`, `display/hyprland.nix`.

## Adding an app
1. New file `modules/programs/flatpak/<app>.nix` exporting
   `flake.modules.homeManager.flatpak<App> = { ... }: { flatpak.apps."<id>" = { ... }; };`
2. Fill only the fields it needs: `overrides` (flatpak override ini), `mimeTypes`,
   `windowRules` (Nix attrsets → `hl.window_rule`, e.g.
   `{ name = "x"; match.class = "^X$"; center = true; }`), `desktopEntry`, `notes`.
3. Add it to exactly ONE category subgroup in `groups/flatpaks.nix` (new category = new subgroup + add to `flatpakGroup`), or import it on a single host. Do NOT also import it
   anywhere else — `lines` options concatenate and would double the text.
4. Build, then diff the generated `mimeapps.list`, `hypr/hyprland.lua`, and
   `flatpak/overrides/<id>` to confirm only the intended lines changed.
5. Header comment: what the quirk was and why (short); long prose goes in `decisions.md`.

## Home isolation (global default, decisions #71)
- `flatpak.globalOverrides` → `overrides/global` = `filesystems=!home;!host;!xdg-desktop;`
  for every flatpak. App data then lives in `~/.var/app/<id>` (an app's `persistent=`
  paths such as Zotero's `Zotero;.zotero` are bind-mounted from there).
- An app that must open user files: add
  `filesystems=${lib.concatMapStrings (d: "${d};") config.flatpak.sharedDirs}` under its
  `[Context]` (module args `{ config, lib, ... }`). Narrower needs (games folder) grant
  their own paths instead.
- Hosts that set `flatpak.sharedDirs` or `flatpak.globalOverrides` REPLACE the default
  (restate the default list when adding folders; `""` opts out of isolation).
- Restoring data from an un-isolated install: move the app's home-level dirs into
  `~/.var/app/<id>/` under the same names (e.g. `~/Zotero` → `~/.var/app/org.zotero.Zotero/Zotero`).
- Check effective permissions: `flatpak info --show-permissions <id>`;
  `flatpak override --user --show` (global) / `--show <id>`.

## Debugging a misbehaving flatpak (workflow that produced this registry)
- `hyprctl clients -j` — class, `xwayland`, `at`/`size` (a dialog at `[0,0]` means the
  app asked for 0,0 → `center` rule; match the DIALOG's class, it can differ from
  the main window's, e.g. OnlyOffice `DesktopEditors` vs `ONLYOFFICE`).
- `flatpak info --show-metadata <id>` — sockets/env the app ships with (X11-only,
  pinned `QT_QPA_PLATFORM`).
- Blurry text under fractional scale = Xwayland; force native Wayland via an
  override, or scale the app itself (`STEAM_FORCE_DESKTOPUI_SCALING`).
- App-owned config files (`~/.var/app/<id>/...`) are NOT Nix-managed: record the
  manual step in the app's `notes`.

## Switch-time checks (warn, never fail)
`homeManager.flatpak` (flatpak.nix) adds the `flatpakChecks` activation hook: every
registry app is checked for being installed (`~/.local/share/flatpak/app/<id>` or
`/var/lib/flatpak/app/<id>`), and each app's `dataDirs` (symlink targets, e.g. under
`~/Documents/games/saves`) are created if missing, WITH a warning. Output: stderr
(`journalctl -u home-manager-$USER -b | grep "flatpak registry"`) plus a desktop
notification when a session bus exists. It cannot be an eval-time `warnings` entry:
evaluation cannot see runtime state. Set `dataDirs` instead of writing your own mkdir hook.

## Gotchas
- Flatpak override files (incl. `global`) are HM read-only symlinks; edit in the app module / `flatpakOpt.nix`, not Flatseal. A pre-existing hand-made `overrides/global` file blocks the HM switch ("would be clobbered"): move it aside first.
- `toLua` renders keys as `["name"] = ...` — valid for Hyprland's Lua API (verified).
- New `.nix` files must be git-tracked (`git add -N`) before `import-tree` sees them.
