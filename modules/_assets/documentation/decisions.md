# Development Decisions Log

Architecture, migration, and operational decisions made while building the
dendritic Nix configuration. This is the **why**; AGENTS.md records the rules,
TODO.md records the *what*, and the skills record the *how*. Cross-module
interface contracts live in `module-contracts.md`; system upkeep commands live
in `maintenance.md`.

Decision entries follow: **Decision → Context/Rationale → Where encoded.**

---

## Part 1 — Architecture foundation (AGENTS.md Rules)

### 1. Aspect-oriented module structure (AGENTS.md Rule 1)
**Decision:** Group modules by *feature aspect*, not target-system class. One
`.nix` file holds all scopes (nixos / homeManager / darwin) for one feature.
No `nixos/`-vs-`home-manager/`-vs-`darwin/` trees.
**Why:** A feature's system-scale and user-scale halves evolve together and
reference the same binaries and configs. Separating by target class fragments
a single concern across three trees and forces cross-tree imports on every
change. This is the core enabling rule for the universal-repo long-term goal.
**Where:** AGENTS.md §3 Rule 1; `modules/display/ghostty.nix`, `hyprland.nix`,
`programs/nvim.nix` (dual-scope modules); display-launcher features isolated
per scope (see #13).

### 2. Path agnosticism via import-tree (AGENTS.md Rule 2)
**Decision:** Every non-underscore `.nix` under `modules/` is auto-imported by
`import-tree`. No explicit relative imports between feature modules. Moving a
file must never break the build.
**Why:** Directory structure becomes pure organization, free to reorganize.
Cross-module sharing is handled by `_lib/` (see #15) and the 2-level registry
(see #6), not by relative `import ../foo.nix`.
**Where:** AGENTS.md §3 Rule 2; `flake.nix` (`inputs.import-tree ./modules`).

### 3. Strict scope separation (AGENTS.md Rule 3)
**Decision:** `flake.modules.nixos.*` = system-wide concerns only (kernel,
bootloader, hardware, systemd services, caches, users, system packages).
`flake.modules.homeManager.*` = user-level concerns only (dotfiles, aliases,
user units, tool config).
**Why:** A user-scale tool does not belong in the system profile and vice
versa; scope drives packaging (see #13) and prevents profile bloat.
**Where:** AGENTS.md §3 Rule 3; the module registry map in `module-contracts.md`.

### 4. Per-module dependency self-containment (AGENTS.md Rule 4)
**Decision:** Every module declares every package it consumes, even if another
module *configures* that tool. Duplicate declarations across modules are
explicitly allowed and encouraged. Presence (packages) and configuration are
independent concerns.
**Why:** Removing a module from a host must never break another module's
runtime. `environment.systemPackages`/`home.packages` merge by concatenation,
so repeats are deduplicated in the final profile — self-containment is free.
**Limits:** Applies to mergeable list options only. Non-list options set to
different values across modules produce "conflicting definitions" — feature
*configuration* is owned by exactly one module. Declare at one scope level
(user tooling → `home.packages`, system services → `environment.systemPackages`).
**Where:** AGENTS.md §3 Rule 4; visible in `modules/display/waybar.nix`,
`showoff.nix`, `otter-launcher/otter.nix` (see #24 for the otter exception).

### 5. Host + feature-flag adaptation pattern
**Decision:** Hosts are thin entry points that aggregate registry modules and
expose feature flags (`isWSL`, `isDesktop`, `isServer`) consumed by modules.
**Why:** One repo must configure any machine; flags let shared modules adapt
evaluation without host-specific branching.
**Status:** Only `workstation` is real today. Skeleton hosts (`wsl`, `ubuntu`,
`macos`, `server`) are defined but blocked on `specialArgs` → `extraSpecialArgs`
(Home Manager 26.05 renamed the argument — see flake-validator skill).
**Where:** AGENTS.md §4; `modules/hosts/workstation.nix`.

### 6. Registry is strictly 2-level → aspect groups as presets
**Decision:** The flake-parts registry is `class -> name -> module` (two
levels only; no nested namespaces). Aggregate presets ("groups") are regular
registry modules whose `imports` reference sibling entries.
**Why:** import-tree/flake-parts flatten nested dirs; namespacing groups
re-introduces the tree the architecture removes. Groups (base/desktop/toolbox)
give hosts a one-line inclusion while keeping every key individually
importable.
**Where:** `modules/groups/{base,desktop,toolbox}.nix`; `workstation.nix`
collapses to `main + hardwareConfig + base + desktop + toolbox + singles`.

---

## Part 2 — Composition & packaging decisions

### 7. No bare NixOS modules in `modules/` (hardwareConfig wrap)
**Decision:** Machine/NixOS-only config must be wrapped as a registry module
(e.g. `modules/system/hardware-t480.nix` →
`flake.modules.nixos.hardwareConfig`), referenced via
`self.modules.nixos.hardwareConfig`.
**Why:** import-tree recurses every non-underscore file into the flake-parts
evaluation; a raw NixOS module (`fileSystems`, `boot.*`, `modulesPath`
imports) recurses/breaks that eval. Verified empirically during t480 wiring.
**Where:** assets-lib skill; `modules/system/hardware-t480.nix`.

### 8. `nixos.main` lean-down + `system/` splits
**Decision:** `modules/configuration.nix` (`nixos.main`) is base identity only:
stateVersion, bootloader + zram, time/locale, users, nix-ld, fonts, base
systemPackages, flatpak, tmpfiles, nix.settings/gc. Feature scopes extracted
to `system/` splits: network, hardware, audio, security, battery, mime,
clipboard.
**Why:** A single 300-line main module defeats modularity; the splits are the
"base system" preset (`nixos.base`) a non-desktop host reuses unchanged.
**Where:** `modules/configuration.nix` header map; `modules/system/*.nix`.

### 9. `nix.settings` / `nix.gc` intentionally stay in `nixos.main`
**Decision:** GC schedule, auto-optimise-store, sandbox, and experimental
features are NOT moved to a split, despite a security split existing.
**Why:** User choice — these are cross-cutting, host-independent infrastructure
settings, not a "feature". Also the source of the maintenance writeup's GC
section (`maintenance.md` §5).
**Where:** `modules/configuration.nix:21` (comment), `nixos.main`.

### 10. Package placement: user tooling → `home.packages`
**Decision:** Every tool with zero system-level consumer moves to the user
scope: fastfetch (home-only), opencode, rclone binary, awww, waypaper,
hypridle/grimblast/brightnessctl/playerctl (into `homeManager.hyprland`),
wl-clipboard (into `homeManager.clipboard`).
**Why:** The user profile is the correct owner of user CLIs; the system
profile should not carry desktop/launcher tooling. Verified by per-module
consumer tracing during Phase 2.5.
**Notable exception:** `xdg-desktop-portal-gtk` MUST stay user-scale — the
daemon only finds it on the user profile (breaks the system otherwise;
user-confirmed).
**Where:** `modules/system/clipboard.nix`, `modules/programs/fastfetch.nix`,
`modules/home.nix` (portal-gtk), TODO Phase 2.5.

### 11. docker removed from systemPackages
**Decision:** docker dropped (unused on this host); the planned docker-service
split is therefore obsolete.
**Why:** User directive — no consumer; removal shrinks the closure.
**Where:** TODO Phase 2.5; absent from `nixos.main` systemPackages.

### 12. Package sourcing tiers (provisioning order)
**Decision:** Packages are sourced in strict tier order — (1) nixpkgs
`pkgs.<name>` → (2) pinned upstream flake input with
`inputs.nixpkgs.follows = "nixpkgs"` → (3) build from source as last resort.
Never skip tiers: a nixpkgs package is not fetched/built; a flake-having repo
is not tarball-fetched.
**Why:** `follows nixpkgs` builds upstream against OUR pinned nixpkgs (single
dependency closure). Tarball `fetchTarball` + local `buildRustPackage` for
wlctl/otter-launcher were eliminated in favor of Tier 2.
**Where:** package-provisioning skill; `flake.nix` (`wlctl`, `otter-launcher`);
`modules/display/tui.nix`, `otter-launcher/otter.nix`.

### 13. `pkgs.system` → `pkgs.stdenv.hostPlatform.system`
**Decision:** All flake-input package lookups use
`inputs.<name>.packages.${pkgs.stdenv.hostPlatform.system}`, never `pkgs.system`.
**Why:** Nixpkgs deprecated the bare `system` accessor; it emitted the
"`'system' has been renamed to/replaced by 'stdenv.hostPlatform.system'`"
evaluation warning on every rebuild.
**Where:** `modules/display/otter-launcher/otter.nix:35`, `waybar.nix:20`,
`tui.nix:18`.

### 14. Home Manager pinned to the matching release branch
**Decision:** `home-manager` input uses `release-26.05` to match the nixpkgs
26.05 pin.
**Why:** The un-branched input resolved to the 26.11 dev cycle, which builds
against nixpkgs 26.05 (via follows) and tripped Home Manager's release check
("versions mismatched"). Matching branches is the fix; suppressing the check
(`home.enableNixpkgsReleaseCheck = false`) is not.
**Where:** `flake.nix`; flake.lock.

---

## Part 3 — Runtime & state decisions

### 15. `_lib/` shared helpers instead of cross-module imports
**Decision:** Shared non-module values live in `modules/_lib/` (browser.nix,
theme.nix, interaction-watch.nix), consumed via explicit relative import from
the needing module. `_lib` never defines `flake.modules.*`, never imports a
feature module.
**Why:** Keeps Rule 2 (path agnosticism) while providing the DRY that was
missing (the legacy `nsp`/`gg` browser-focus idiom duplicated browser domain
knowledge that `_lib/browser.nix` now owns).
**Where:** assets-lib skill; `modules/_lib/*.nix`.

### 16. Theme zero-baseline: path indirection
**Decision:** No Nix config encodes a theme value. `~/.local/share/theme/
active.json` is the single source of truth; ghostty pulls the active theme via
a stable `config-file` path (`generated/ghostty/theme.conf`) that sync-ghostty
rewrites at runtime. `home.activation.initTheme` re-syncs after every switch.
**Why:** The deployed ghostty config never changes, so a home-manager switch
can never reset the theme; theme is inherently persistent state. This was the
"zero-baseline refactor" following the static-`theme =`-line approach.
**Where:** `modules/display/theme.nix`, `modules/display/ghostty.nix`,
`modules/_lib/theme.nix` (shared paths).

### 17. Theme state is NOT a `services.state` item
**Decision:** `active.json` deliberately not registered in the
`services.state.items` framework (see `../plans/deferred/state-implementation.md`), despite
being persistent state.
**Why:** That framework is systemd-based snapshot/restore for root services —
overkill for a user file that persists naturally; it belongs on the future
impermanence persist path instead.
**Where:** TODO Phase 3 (zero-baseline refactor); `modules/_assets/plans/
deferred/state-implementation.md`.

### 18. GTK palette-only contract
**Decision:** The generated GTK CSS (`~/.config/gtk-{3,4}.0/gtk.css`) is
palette-only — `@define-color` lines, NO element rules.
**Why:** It is user-priority CSS loaded by EVERY GTK3/GTK4 app. Element rules
leaked: an opaque `window` background killed ghostty transparency/blur; a
`label { color }` rule turned waybar's workspace numbers white; `.drag` themed
ripdrag's pill. Postmortem: `modules/_assets/documentation/ghostty-transparency.md`.
**Where:** `modules/display/theme.nix` header (trimmed; see
`module-contracts.md`), `documentation/ghostty-transparency.md`.

### 19. Shared interaction watcher unifies showoff + otter
**Decision:** One process-agnostic cursor watcher,
`modules/utils/interactionWatch.nix`, replaces otter's broken `dismiss-on-pointer.sh`
and showoff's inline watcher. Modelled on showoff's WORKING watcher.
**Why:** Two implementations of the same idea; otter's `pgrep -f` pattern
never matched (the real comm is bare `otter-launcher`), so dismiss never
fired. A single tested helper with `--on-move` callbacks removes the class of
bug.
**Where:** `modules/utils/interactionWatch.nix` (flake-parts module with
`flake.utils.interactionWatch` export); consumers showoff + otter via
`self.utils.interactionWatch pkgs`.

### 20. Dismiss = `pkill -x otter-launcher` (exact comm)
**Decision:** Launcher dismissal uses exact-comm `pkill -x otter-launcher`;
the bail check uses `--bail-comm otter-launcher` (exact `pgrep -x`).
**Why:** Verified live — the launcher's comm is `otter-launcher`; `pkill -x`
kills only the launcher, its window closes naturally, the persistent ghostty
server survives. `hyprctl dispatch closewindow` is broken under the Lua config
(`hl.dispatch` hook); regex matches over-match the ghostty server
(`--class=com.otter.launcher`) and the spawning client. See #19.
**Where:** `modules/display/otter-launcher/otter.nix` (otter-launch + bail).

### 21. Ghostty config ownership contract
**Decision:** `homeManager.ghostty` is the SOLE owner of
`xdg.configFile."ghostty/config"`. The theme module must not declare it.
**Why:** Two modules setting the same non-mergeable option = conflicting-
definition error. Ownership + runtime-only theming (see #16) is the interface.
**Where:** `modules/display/ghostty.nix` + `theme.nix` (now via
`module-contracts.md`).

### 22. Waybar/hyprland PATH strategy
**Decision:** In desktop configs, user-scope binaries are referenced by
absolute store path; system-scope binaries (nmcli, wpctl, hyprctl) stay
PATH-based; module-owned wrappers stay PATH-based until their focused passes
land.
**Why:** The graphical session does not reliably carry the Home Manager
profile on PATH; absolute paths guarantee the binary regardless of session
environment. Discovered when keybinds silently failed post-switch.
**Where:** `modules/display/waybar.nix`, `hyprland.nix` (headers → contracts).

### 23. `systemd.enable = false` for waybar/hyprland; awww→waypaper chain (reverted)
**Decision:** Home Manager's systemd integration is disabled for waybar and
hyprland — UWSM tracks their execution. Wallpaper restoration originally ran
via `waypaper-restore.service` (Requires `awww-daemon.service`), replacing a
duplicate `waypaper --restore` autostart line. **Reverted 2026-08-11:** under
UWSM `graphical-session.target` never activates, so both units were dead code
and wallpaper was never restored after rebuild. `awww-daemon` and
`waypaper --restore` now launch via `hl.exec_cmd` in the hyprland autostart
block (restore deferred 0.5s); the systemd units were removed.
**Why:** UWSM is the session manager of record; the unit chain proved inert
because its trigger target never fires in this session model. Launching from
`hyprland.start` guarantees the compositor is up and WAYLAND_DISPLAY is set.
**Where:** `modules/display/hyprland.nix`, `waypaper.nix`, `awww.nix`.

### 24. Rule 4 Hybrid — otter's module-owned CLI exception
**Decision:** Otter gets a narrow, documented exception: the module-owned CLIs
(`theme`, `otter-apps`) that live in sibling modules and cannot be cleanly
re-declared as `home.packages` are audited by `otter-diagnose` (18 checks)
plus a `home.activation` warning hook that never fails the build.
**Why:** Full Rule 4 compliance is impossible for wrappers another module
owns; auditing converts "assumed present" into "warned if missing" without
breaking rebuilds.
**Where:** this document #24; `modules/display/otter-launcher/otter.nix`
(otter-diagnose + activation hook).

### 25. `config.toml` token protocol (mkOtterConfig)
**Decision:** `config.toml` is a template with `@TOKEN@` placeholders;
`mkOtterConfig` substitutes them so menu variants (app/pow) are attrset
overrides. Tokens live in both files — adding one means editing both.
**Why:** Two near-identical configs (app vs power menu) were hand-maintained
in legacy; substitution collapses the duplication. Legacy collapsed 2
duplicate token pairs during the port.
**Where:** `modules/display/otter-launcher/otter.nix` (mkOtterConfig),
`config.toml`.

### 26. Waybar weather + otter-open PATH note
**Decision:** Until the focused otter pass lands, waybar's `otter-open`
on-click is PATH-based; weather exec uses absolute curl/sed. Fastfetch/btop
declared in showoff for the tmux panes (Rule 4).
**Where:** `modules/display/waybar.nix`; see `module-contracts.md` for the
module-owned wrapper status table.

---

## Part 4 — Process & validation decisions

### 27. Validation workflow (parse → registry → drvPath gates)
**Decision:** Before every commit: `nix-instantiate --parse` sweep over all
modules, registry eval (`nix eval .#modules --apply ...`), then
`toplevel.drvPath` + `home-manager activationPackage.drvPath` dry evals as the
exit gates.
**Why:** Full `nixos-rebuild switch` on every change is slow and risky; the
drvPath evals type-check the whole system + user config without building.
**Where:** flake-validator skill; TODO validation status sections.

### 28. Git dirty-tree gate
**Decision:** Files must be `git add`ed before evaluation/build — the flake
only sees tracked files. New `.nix`/asset files invisible to the build until
staged.
**Why:** Nix resolves path literals against the git tree; an untracked
`config.toml` or icon silently evaluates as "not found" (or worse, a stale
tracked copy is used). Hit during the otter port.
**Where:** flake-validator skill; package-provisioning skill (step 1 of
validation); `maintenance.md` §2.

### 29. Hash-granularity gate CLOSED
**Decision:** drvPath/package-order differences are NOT a validation signal
unless something is actually breaking. Only eval success + config equivalence
matter.
**Why:** Legitimate reorderings (input follows, module merge order) shift
store hashes without any behavioral change; chasing them produced noise.
**Where:** TODO Phase 2.5 (user directive 2026-08-10).

### 30. Legacy snapshot kept as reference
**Decision:** `/etc/nixos/{configuration,home,hardware-configuration}.nix` +
legacy modules copied to tracked `legacy/`; `/etc/nixos` left as the dormant
pre-switch config (gitignored symlink).
**Why:** Frozen source-of-truth reference for Phase 3 ports and debugging.
Note: `legacy/` carries the pre-fix gtk.css transparency bug — always port
from the LIVE `/etc/nixos` tree, not `legacy/` (see theme.nix provenance).
**Where:** TODO Phase 2.5; `legacy/`.

### 31. `_assets` must stay tracked; root `.gitignore` anchor
**Decision:** `modules/_assets/` (icons, wallpapers, images, docs) is tracked;
the root `.gitignore` rule is root-anchored (`/_assets/`) so `modules/_assets`
is included. Asset paths resolve from the consuming file's own directory.
**Why:** Pure flake evaluation requires tracked assets; un-anchoring the
ignore would silently exclude the icons/wallpapers the modules reference.
**Where:** assets-lib skill; flake-validator skill; `.gitignore`.

### 32. Shell-integration defaults explicitly off
**Decision:** `home.shell.*` integrations (fish/ion/nushell/zsh) explicitly
disabled in `homeManager.cmdLine`; bash is the only interactive shell.
**Why:** Home Manager 26.05 defaults every integration on; e.g. fzf enables
its nushell integration and trips an assertion (requires fzf ≥ 0.73.0).
**Where:** `modules/programs/cmdLine.nix`.

### 33. Frozen / do-not-touch items
- `homeManager.cmdLine` `bashrcExtra` hm-session-vars sourcing — user reported
  issues; do NOT touch without explicit go-ahead (TODO stretch).
- `services.state.items` bluetooth persistence — REACH, left as-is (TODO
  stretch; `../plans/deferred/state-implementation.md`).
- Ghostty window rules/classes in hyprland (incl. the dead `com.center.focus`
  rule) — deliberately kept as legacy (phase-3 decision, void).
- `dk`/`obs` config.toml menu stubs — left as-is (phase-3 decision).

### 34. Adaptive nvim plugin framework
**Decision:** Feature modules contribute nvim plugin specs, completion sources,
and LSP servers via generated Lua files that are activation-merged into the
nvim config directory. Base configs use `pcall(require, "lean.<feature>")`
to load features at runtime — missing features degrade silently.
**Why:** The base nvim config deploys as a store symlink via
`xdg.configFile."nvim"`. Feature modules can't add files alongside a store
symlink (HM can't write inside store paths). The activation hook resolves the
symlink, copies the directory, and layers feature files on top. This keeps
nvim light when features aren't imported — zero plugins, zero LSPs, zero cost.
**Where:** `modules/research/obsidian.nix` (activation hook + feature files),
`_assets/dotfiles/nvim/init.lua` (pcall pattern), `lsp.lua` (feature LSP
merge), `module-contracts.md` C21.

### 35. Obsidian.nvim legacy_commands + explicit keymaps
**Decision:** Set `legacy_commands = false` in obsidian.nvim opts and define
custom keymaps (`gl`, `[o`, `]o`) via lazy.nvim's `keys` spec. Picker forced
to `mini.pick` (auto-detect failed).
**Why:** obsidian.nvim v4 deprecated CamelCase commands (`:ObsidianFollowLink`)
in favor of `:Obsidian <cmd>` subcommands. Setting `legacy_commands = false`
silences deprecation warnings and ensures new API usage. `ui.enable = false`
does NOT control keymaps — `vim.g.obsidian_default_keymap` does (defaults to
true). Explicit `keys` entries ensure the custom keymaps work regardless of
obsidian.nvim's internal autocmd setup. Auto-detect for picker failed; forcing
`mini.pick` avoids falling back to the built-in native UI.
**Where:** `modules/research/obsidian.nix` lines 52-55, 58, 68.

### 36. Blink-cmp-bibtex trigger override
**Decision:** Use `provider.override.get_trigger_characters` to return
`{ "@" }` for the bibtex source, rather than relying on blink.cmp's default
trigger detection.
**Why:** The pandoc citation matcher (which detects `@citekey` syntax) does NOT
declare any trigger characters. Without the override, blink.cmp never invokes
the bibtex source on `@` keystrokes — it only triggers from the buffer source's
fallback. The override forces blink.cmp to activate the bibtex source when the
user types `@`.
**Where:** `modules/research/obsidian.nix` lines 113-117.

### 37. BibTeX auto-discovery via recursive glob
**Decision:** Replace hardcoded `global_files` list with a `discover_bib_files()`
Lua function that recursively globs `~/Documents/me/vault/**/*.bib` and
`~/Documents/test/**/*.bib` at load time.
**Why:** User has many `.bib` files across their research career (e.g.
`~/Documents/me/vault/class/26-summer/DBM/dbm_paper.bib`). Manual listing is
unsustainable and requires config edits whenever a new `.bib` file is created.
Recursive glob auto-discovers all bibliography files in vault directories.
**Where:** `modules/research/obsidian.nix` lines 29-43, 91.

### 38. Research group (dedicated preset)
**Decision:** Research-aspect modules aggregate into `homeManager.researchGroup`
(`groups/research.nix`) — separate from `toolbox` (core dev tools, no GUI)
and `desktop` (display/compositor). The group contains `research` (pandoc +
texlive), `obsidian` (nvim vault integration), and `zotero` (flatpak desktop
entry).
**Why:** Toolbox is deliberately core developer tools only (shell, git, tmux,
nvim base, yazi, opencode). Research tools are GUI-adjacent (pandoc produces
docx/pdf, Zotero is a GUI app) and carry nvim extension baggage (obsidian.nvim,
blink-cmp-bibtex). A dedicated group keeps concerns isolated and lets hosts
opt in to the full research stack with one import.
**Where:** `modules/groups/research.nix`, `workstation.nix`,
`module-contracts.md` C16.

### 39. Research aspect redundancy cleanup
**Decision:** Remove dead code, deduplicate configs, and add community-recommended
obsidian.nvim defaults. Specifically:
- Removed `researchLspLua` + generated `lsp.lua` — redundant with `lsp` table
  in `init.lua`; base `lsp.lua` reads from `lean.research.lsp` via pcall.
- Removed redundant `dependencies = { "saghen/blink.cmp" }` from bibtex spec.
- Removed redundant `default` list in blink.cmp deep-merge spec.
- Added `frontmatter = { enabled = false }` — prevents auto-formatting of YAML
  on save (community consensus from meow_d blog, froko gist).
- Added `checkbox = { create_new = false, order = { " ", "x" } }` — disables
  paragraph-to-checkbox on Enter; limits to 2 standard states.
- Added `booktabs` + `mdwtools` to texlive — required by pandoc's default
  xelatex template for table rules and table footnotes.
**Why:** The generated `lsp.lua` was identical to the `lsp` table already in
`init.lua`. `frontmatter` and `checkbox` are universally recommended by the
obsidian.nvim community. `booktabs`/`mdwtools` were discovered via nix-shell
testing as missing template dependencies.
**Note:** Attempted `default = function(list)` pattern (blink.cmp's recommended
way to extend sources) but it conflicts with obsidian.nvim's
`check_completion_availability` — that function iterates blink.cmp's config and
calls any functions it finds, passing nil. The `per_filetype` rewrite remains.
**Where:** `modules/research/obsidian.nix`, `modules/research/default.nix`,
`module-contracts.md` C21.

### 40. Vault root workspace + templates
**Decision:** Expand obsidian.nvim workspace from `research/` subfolder to full
vault root (`~/Documents/me/vault`). Add `templates.folder = ".templates"`
with `<leader>nt` keybinding for `:ObsidianTemplate`.
**Why:** Vault restructured with 3-layer indexing (folders → faceted tags →
wikilinks). MOCs, concept notes, class notes, and projects live outside
`research/`. Workspace must cover full vault for wikilink resolution.
Templates consolidated into vault-wide `.templates/` directory.
**Where:** `modules/research/obsidian.nix`.

### 41. BibTeX hierarchical walk
**Decision:** Replace recursive `**/*.bib` glob with a `global_files` function
that receives `bufnr` and walks up from the buffer directory to the vault root
(directory containing `.obsidian/`), collecting `*.bib` at each level. Each
buffer only sees `.bib` files in its directory chain up to the vault root.
**Why:** Static `global_files` list gave every buffer access to every `.bib`
file across all vaults. Per-buffer scoping prevents cross-vault pollution and
matches the user's mental model (a paper sees its own references plus parent
directories up to the vault root).
**How:** `global_files = discover_bib_files` (function reference, not call).
blink-cmp-bibtex's `scan.resolve_option` calls it via `pcall(value, bufnr)`
per completion round. `pcall` silently catches errors, so the function wraps
its own body in `pcall` for debuggability. Nix `''` string requires `''''`
escaping for Lua `''` literals.
**Where:** `modules/research/obsidian.nix`.

### 42. No Podman/Docker — stay Nix-native for container images
**Decision:** Do not enable Podman or Docker. Prefer native NixOS service modules
(`services.*`) for all services. If a third-party OCI image is ever required,
build it with `pkgs.dockerTools` (Nix derivation, no daemon) rather than pulling
from a registry at runtime.
**Why:** User has no Docker/Podman experience and the server architecture
(`server-architecture-decisions.md`) already settled on native `services.*`
modules for all planned services (Nextcloud, Adguard, WireGuard). Adding Podman
introduces a foreign ecosystem (image registries, Dockerfiles, volume management)
outside the Nix module system with no current use case. `pkgs.dockerTools` covers
the edge case of needing to produce or consume OCI images without adopting the
Docker/Podman runtime.
**Where:** `modules/programs/sandbox.nix`, `modules/_assets/plans/vm-sandbox-integration.md`.

### 43. Sandbox infrastructure as a program module
**Decision:** Create `modules/programs/sandbox.nix` (`nixos.sandbox`) to enable
virtualization infrastructure (libvirtd + KVM). No aspect group — hosts opt in
by importing `self.modules.nixos.sandbox` directly. Actual sandbox definitions
(vmVariant config, container declarations) stay per-project or per-host, not
baked into the system config.
**Why:** System-level enablement (libvirtd daemon, user groups, KVM access) requires
root and kernel config — it belongs in NixOS scope. But sandbox *definitions*
(the shape of each VM/container) are project-specific concerns that should travel
with the code, not pollute the host config. The module owns the platform; hosts
and projects own the instances.
**Where:** `modules/programs/sandbox.nix`, `modules/_assets/documentation/module-contracts.md`.

### 44. Noctalia Shell replaces hand-rolled display stack (stable)
**Decision:** Replace the hand-rolled waybar + theme + awww + waypaper stack
with Noctalia Shell on the stable workstation host. Noctalia provides: theme
engine, top bar, dock, wallpaper management, clipboard history, and
notification daemon — all via a single `programs.noctalia.enable` HM module.
**Why:** The hand-rolled stack (waybar config/style, theme.nix profile sync,
awww notification daemon, waypaper wallpaper restore) carried significant
maintenance burden and fragile autostart chains (decision #23). Noctalia is a
purpose-built Hyprland companion with native theme generation, built-in battery
widget (reads UPower D-Bus), and documented TOML config. Validated with
`noctalia config validate` (zero warnings). Otter-launcher kept (user preference);
showoff ported to terminal abstraction.
**Where:** `modules/display/desktop/noctalia.nix`, `groups/desktop.nix`,
`module-contracts.md` C23.

### 45. Foot replaces ghostty (stable stack)
**Decision:** Use foot terminal on the stable workstation host; ghostty remains
on the experimental laptop host.
**Why:** Noctalia's theme engine generates foot INI theme files natively. Foot
is a mature, lightweight Wayland-native terminal with native HM integration
(`programs.foot.enable`). Ghostty remains on the experimental stack (laptop)
where the full hand-rolled theme engine is still active. The terminal is fully
abstracted via `_lib/terminal.nix` — consumer modules never hardcode the terminal
name.
**Where:** `modules/display/desktop/foot.nix`, `hosts/workstation.nix`,
`module-contracts.md` C22.

### 46. 3-host split: laptop (experimental), workstation (Noctalia stable), server (headless)
**Decision:** Split into three distinct host configurations:
- **workstation** (`custom.terminal = "foot"`): Noctalia shell, foot terminal,
  lean stable stack. Production desktop.
- **laptop** (`custom.terminal = "ghostty"`): Full experimental stack (waybar,
  ghostty, theme engine, awww, waypaper). Development/experimental desktop.
- **server** (empty stub): Headless, no display stack. Future work.
**Why:** The experimental stack (waybar, ghostty, theme engine) carries ongoing
maintenance burden and instability. The stable stack (Noctalia, foot) is
purpose-built for Hyprland and requires minimal config. Separating hosts lets
the production workstation stay stable while the laptop serves as a sandbox for
new features. Both hosts share core infrastructure (hyprland, tui, otter,
showoff) via the terminal abstraction.
**Where:** `modules/hosts/{workstation,laptop,server}.nix`,
`module-contracts.md` host wiring section.

### 47. Terminal abstraction via `_lib/terminal.nix`
**Decision:** Create a terminal abstraction library (`_lib/terminal.nix`) that
provides terminal-agnostic exec, execClass, and package helpers. Hosts select
their terminal via a NixOS option (`custom.terminal`), and all consumer modules
(hyprland, waybar, showoff, otter, tui) use the abstraction instead of
hardcoding terminal names.
**Why:** Multiple modules needed to launch commands in terminal windows
(hyprland keybinds, waybar clicks, showoff dashboard, otter launcher). Without
abstraction, every module would need a `terminalName` parameter and terminal-
specific branching (foot `--app-id` vs ghostty `--class`). The abstraction
centralizes this: one library owns the exec logic, consumers just call
`terminal.exec` or `terminal.execClass`. Adding a new terminal requires editing
only `_lib/terminal.nix` and the host's `custom.terminal` value.
**Where:** `modules/_lib/terminal.nix`, `module-contracts.md` C22.

### 48. UPower for Noctalia battery widget
**Decision:** Enable `services.upower.enable = true` in `system/battery.nix`
to provide battery status via D-Bus for the Noctalia battery widget.
**Why:** Noctalia's battery widget and Control Center battery settings read
from the UPower D-Bus service (`org.freedesktop.UPower`). Without UPower
enabled, both are empty. UPower does NOT conflict with TLP: TLP manages power
policies (CPU governor, charge thresholds, PCIe ASPM); UPower provides
read-only battery status. Both can coexist — TLP is the policy engine, UPower
is the status reporter.
**Where:** `modules/system/battery.nix`, `module-contracts.md` C27.

### 49. `--class` → `--app-id` migration for foot
**Decision:** Replace all hardcoded `--class` flags with `terminal.execClass`
which branches: foot uses `--app-id`, ghostty uses `--class`. This affects
otter-launcher, showoff, and any other module spawning classified terminal
windows.
**Why:** Ghostty's `--class` flag is not recognized by foot. The otter-launcher
`otter-launch` script, showoff spawn/kill logic, and all other terminal-spawning
code silently failed with foot because `--class` is a no-op unknown flag.
The `execClass` function in `_lib/terminal.nix` resolves this by using the
correct flag per terminal. Showoff's class names also changed from `com.waybar.tui`
to `showoff.dash`/`showoff.sec` (dots, not dots-as-separators) for cross-terminal
compatibility.
**Where:** `modules/_lib/terminal.nix` (execClass), `modules/display/otter-launcher/otter.nix`,
`modules/display/experimental/showoff.nix`, `module-contracts.md` C5.

### 50. Showoff ported to terminal abstraction
**Decision:** Port showoff.nix to use `_lib/terminal.nix` for terminal exec
and class flags, removing all hardcoded ghostty references.
**Why:** Showoff spawns terminal windows for its dashboard and secondary views.
Without the terminal abstraction, it would need its own `terminalName` parameter
and terminal-specific branching. The port gives it the same `terminal.exec`,
`terminal.term`, and `CLASS_FLAG` (foot: `--app-id`, ghostty: `--class`) that
other modules use. pgrep/pkill patterns updated for foot's `--app-id` syntax.
tmux config updated to remove ghostty-specific `terminal-overrides` line.
**Where:** `modules/display/experimental/showoff.nix`, `module-contracts.md` C18.

### 51. TUI apps inherit terminal colors — no templates needed
**Decision:** TUI apps (nvim, btop, starship, opencode, tmux) do NOT need
Noctalia template plugins or community templates. They inherit the full
16-color palette from the active terminal emulator (foot) via standard
terminal color escape sequences.
**Why:** Noctalia's template engine generates config files for GUI apps that
read file-based themes (GTK, Qt, VSCode, Discord, etc.). TUI apps read
`terminal.color0`–`terminal.color15` directly from the terminal's palette.
Our foot terminal passes the full Catppuccin 16-color palette to all child
processes. Adding neovim/btop/starship/opencode templates would be redundant.
**Where:** `modules/_assets/documentation/user/noctalia-guide.md` §4 ("Which
apps need templates vs. which inherit terminal colors").

### 52. Terminal/dev theming integration: Approach A contract + noctalia-theme-sync
**Decision:** All terminal and dev tool theming follows "Approach A": Noctalia
(or theme engine) writes generated color files; program modules source them
agnostically without knowing who wrote them. A single `noctalia-theme-sync`
script fans out palette changes to all dev tools on every `colors_changed` hook.
**Why:** Clean module isolation — noctalia.nix owns the sync logic, program
modules own their config. Same file, different sources possible (noctalia vs
experimental theme.nix). The sync script parses the foot theme once and pushes
colors to: tmux (write `colors.tmux`), foot (OSC escape sequences), nvim
(remote-expr to clear cache + re-apply colorscheme), and opencode (SIGUSR2 to
force palette re-detection).
**Key finding:** SIGWINCH does NOT trigger palette re-detection in opencode —
it only handles terminal resize. SIGUSR2 is the correct signal for forcing
palette refresh. Verified by source code analysis of opencode's signal handlers.
**Where:** `modules/display/desktop/noctalia.nix` (noctalia-theme-sync script),
`module-contracts.md` C24-C26, `decisions.md` #52.

### 53. Options module pattern — auto-wiring defaults (Option A)
**Decision:** Eliminate `modules/_lib/` and all feature-module config setting.
Options files declare `options.*` with defaults that auto-resolve. Hosts set
config overrides only when divergent from defaults. Feature modules create
derivations and add to `home.packages` but NEVER set config values.
**Why:** Three categories of config values have different ownership needs:
- **Host identity** (`terminal.name`, `browser.name`): host owns
- **Derived computations** (`terminal.term`, `browser.command`): computed lazily
  from identity — nobody should set these manually
- **Custom derivations** (`utils.notifySend`): created by feature modules — hosts
  shouldn't redefine these
Option A solves all three cleanly: options files compute derived values lazily
from identity choices, and reference flake outputs for custom derivations. Hosts
are clean (2-3 lines of identity choices). No intermediate config-setting modules.
**Pattern:**
1. `modules/options/<name>Opt.nix` — declares `options.*` with `mkDefault`
   values that auto-resolve. Suffix `Opt` enables mini.pick file searching.
2. Feature modules create derivations, add to `home.packages`, export via
   flake outputs. Do NOT set config values.
3. Hosts set config overrides (identity choices). Most config resolved by defaults.
4. `modules/groups/options.nix` — bundles all `options/*Opt.nix` files.
5. No merged modules. No intermediate config-setting modules.
**Key design points:**
- Derived values use lazy `config.*` references: `term.default = "${pkgs.${config.terminal.name}}/bin/${config.terminal.name}"`
- Custom derivation defaults reference flake outputs: `default = self.utils.notifySend`
- Any host can override any value: `config.terminal.name = "ghostty"` cascades to all derived values
**Supersedes:** #53 (previous options pattern) and #47 (merged terminal pattern).
**Where:** `modules/options/{browser,terminal,theme,utils}Opt.nix`,
`modules/groups/options.nix`, `modules/utils/{notifySend,interactionWatch}.nix`,
`modules/system/mime.nix` (NixOS + HM scopes).

### 54. `lib.getExe` / `lib.getExe'` replaces `${pkgs.<name>}/bin/<name>`
**Decision:** Replace all `${pkgs.<name>}/bin/<name>` patterns with
`lib.getExe pkgs.<name>` (uses `meta.mainProgram`) or `lib.getExe' pkgs.<name> "binary"`
(for packages where mainProgram differs from pname, e.g. `coreutils`, `gnused`,
`jolt-tui`). Wrapped packages (`writeShellApplication`) use `lib.getExeFromWrappers`.
**Why:** `lib.getExe` ensures the correct output is chosen (packages can split
`bin` into a separate output). It reduces boilerplate — the path is derived from
the package's `meta.mainProgram` rather than hardcoded. For packages without
`meta.mainProgram` (e.g. `coreutils`), `lib.getExe'` with an explicit binary
name is required. This is a mechanical refactor with no behavioral change.
**Where:** All `.nix` files under `modules/` — 38 instances replaced across
hyprland, theme, ghostty, waybar, showoff, cmdLine, rclone, initProject,
otter, tui, notifySend, interactionWatch.

### 55. mimeDefaults merged into mime.nix — single file, dual scope
**Decision:** Folded `programs/mimeDefaults.nix` into `system/mime.nix`,
exporting both scopes from one aspect (`flake.modules.nixos.mime` = custom-mime
package; `flake.modules.homeManager.mimeDefaults` =
`xdg.mimeApps.defaultApplications`). Deleted `programs/browser.nix`
(declarations moved into `options/browserOpt.nix`).
**Why:** The NixOS-side custom-mime package and the HM-side associations are
two halves of one concern; keeping them in separate files forced cross-scope
coordination for no isolation benefit. Dual-scope export follows the
aspect-oriented rule (#1).
**Where:** `modules/system/mime.nix`, `modules/options/browserOpt.nix`,
contract C4.

### 56. Host option scaffold — possibility-space options with shared let-in defaults
**Decision:** `modules/options/hostOpt.nix` declares a `host.*` option tree in
BOTH scopes (sibling exports `nixos.optionsHost` + `homeManager.optionsHost`)
covering what any host *can be*: `isNixos`, `isWsl`, `displayProtocol`,
`shell`, `identity.{username,email,gitUsername,gitEmail}`. Defaults encode the
user's standard practice so template hosts (clone repo onto a new device →
make a host file → build) need zero overrides. Options may exist ahead of
consumers — this is deliberate scaffolding, each description names its
consumer.
**Why:** The near-term goal is skeleton/template hosts for wsl/linux/etc.
Encapsulating "what a host can even be" as typed options with standard-practice
defaults makes new-host creation an override exercise instead of a config
authoring exercise.
**Key sub-decisions:**
- **Cross-scope default sharing via file-level let**: nixos and HM are separate
  module-system evals; an HM default can never read nixos-scope config
  (standalone-HM hosts have no nixos eval at all). Shared literal defaults
  (`stdPractice`) live in one `let` consumed by both declarations. Semantic
  inheritance (`gitUsername ← username`) uses same-scope `config.host.identity.*`.
- **No per-host bridges**: rejected mirroring nixos values into nested HM via
  `mkDefault` blocks in host files — cascade machinery is deferred until a real
  nixos-side override need appears; hosts stay thin.
- **isNixos is tautological in nixos scope** (a `nixosSystem` IS NixOS) but
  meaningful in HM scope: standalone-HM hosts set false to enable foreign-distro
  behavior (`targets.genericLinux`). Kept symmetric for scaffold clarity.
- **First consumer wired practically before expansion**: `homeManager.git` now
  reads `config.host.identity.gitUsername/gitEmail`; further branching
  (clipboard/cmdLine on `isWsl`/`displayProtocol`/`shell`) deferred until the
  other hosts are defined.
**Gotchas hit:** sibling-export requirement (nested `flake.modules.*` inside a
module body breaks the inner class's eval); untracked file invisible to flake
eval until `git add`; `--raw` cannot print boolean eval results.
**Where:** `modules/options/hostOpt.nix`, `modules/groups/options.nix`
(both classes), `modules/programs/git.nix`, contract C28.

---

### 57. WSL interop shims — vendored win32yank, native wslview
**Decision:** Two nixpkgs gaps in the pinned 26.05 tree are closed locally:
1. **win32yank** is absent → `system/clipboard.nix` vendors the upstream
   release (v0.0.4 x64 zip via `fetchzip { stripRoot = false; }` — flat zip)
   into a `runCommand` derivation installing the PE binary as both
   `win32yank.exe` and a `win32yank` symlink (nvim's provider probes `.exe`
   first, falls back to bare name; WSL interop executes PE binaries directly).
2. **wslu** was REMOVED from nixpkgs (upstream archived/discontinued; attr
   survives only as an alias that throws) → a one-line `writeShellScriptBin`
   shims `wslview` via `/mnt/c/Windows/System32/cmd.exe /c start ""`.
**Why:** Toolbox's unmanaged installs (`sudo tee /usr/local/bin`) violated Nix
ownership; upstream removals must not resurrect dead dependencies. Shims are
scoped to the clipboard aspect (sole consumer) and gated on `host.isWsl`
(C28), so workstation/laptop closures are untouched.
**Gotchas hit:** fetchzip rejects flat zips without `stripRoot = false`;
HM has no `fonts.packages` option (user fonts go in `home.packages`);
standalone-HM outputs require `inputs.home-manager.flakeModules.home-manager`
imported in flake-parts wiring or multiple files defining
`flake.homeConfigurations.<key>` collide ("expected to be unique").
**Where:** `modules/system/clipboard.nix`, `modules/hosts/{linux,wsl}.nix`,
`modules/flake-parts.nix`, contract C28.

---

### 58. PAM faillock lockout + kernel sysctl hardening batch
**Decision:** `nixos.security` gained `security.pam.services.{login,sudo,sshd}.logFailures
= true` + `rules.auth.faillock.settings = { deny = 5; unlock_time = 900; }`
(5 failed attempts → 15 min lockout), plus five sysctl additions:
`kernel.yama.ptrace_scope`, `kernel.dmesg_restrict`, `net.ipv4.tcp_syncookies`,
`fs.protected_hardlinks`, `fs.protected_symlinks`.
**Why:** Audit of `modules/system/{network,security}.nix` against the
multihost Tailscale-SSH workflow found no lockout policy and easy sysctl
wins with no downside. `logFailures = true` turns on nixpkgs' own built-in
`pam_faillock` rule — no hardcoded `modulePath` needed, it resolves from
`config.security.pam.package` internally.
**Gotchas hit:** `security.pam.services.<name>.rules` is upstream-flagged
experimental ("subject to breaking changes without notice") — re-check
against the pinned nixpkgs's `pam.nix` after any nixpkgs bump.
**Where:** `modules/system/security.nix`, `modules/_assets/plans/security-hardening.md`
items 4/6.

---

### 59. `host.trustedSshKeys` — declarative inter-device SSH trust, then disable password auth
**Decision:** New dual-scope option `host.trustedSshKeys` (list of
authorized_keys-format strings, default `[ ]`) in `hostOpt.nix`, consumed by
`users.users.${config.host.identity.username}.openssh.authorizedKeys.keys`
on NixOS hosts and by a new `flake.modules.homeManager.network` export on
standalone-HM hosts. Once verified working fleet-wide (t480 ↔ work desktop,
iPhone/Termius → t480), `services.openssh.settings.PasswordAuthentication`
and `KbdInteractiveAuthentication` were set to `false` on the t480.
**Why:** The existing SSH story rested entirely on an unmanaged account
password. The keys involved were already public (pre-existing, separately
GitHub-registered per device) — no secrets-management blocker, since public
keys are safe to commit standalone.
**Key sub-decisions:**
- **NixOS vs. standalone-HM authority split**: NixOS renders declared keys
  to `/etc/ssh/authorized_keys.d/<user>`, a file separate from
  `~/.ssh/authorized_keys` — `sshd`'s `AuthorizedKeysFile` checks both, so
  this coexists with anything else appending directly to the home-dir file
  (e.g. Claude Code's own SSH access). Standalone HM has no such split
  available (would require editing the foreign distro's system
  `sshd_config`) — `homeManager.network` instead uses an **idempotent
  append-if-missing `home.activation` script**, not `home.file` full
  ownership, specifically so it never clobbers keys something else wrote.
  Trade-off: Nix can't prune a key it once added if later removed from the
  option — acceptable for a file other things legitimately share.
- **`host.hostName` promoted the same session** (no default, nixos-scope
  only — an unset value is a hard eval error) after auditing
  `networking.hostName` for the same reason: `workstation`/`laptop` are two
  configs for the *same* physical t480 today, so sharing a hostname is
  correct now, but the option exists so the Framework 13/server split can
  diverge without an untangling job later.
**Gotchas hit:** a literal `elichall` was hardcoded on the first pass of the
`authorizedKeys.keys` line — fixed to `config.host.identity.username`.
Tailscale SSH (`tailscale up --ssh`) silently intercepts port 22 over the
tailnet interface, superseding the real `sshd` entirely — this blocked
verification on the work desktop until `tailscale set --ssh=false` was run
there; check `ssh -v <host> true 2>&1 | grep "remote software version"`
(`OpenSSH_...` vs `Tailscale`) on any future host before assuming a
PAM/sshd change takes effect.
**Where:** `modules/options/hostOpt.nix`, `modules/system/network.nix`,
`modules/hosts/{workstation,laptop}.nix`, `modules/hosts/derivations/work.nix`,
contract C29, `modules/_assets/plans/security-hardening.md` items 1-2.

---

### 60. Google Authenticator TOTP chosen for SSH 2FA on select hosts
**Decision:** Google Authenticator TOTP (`pam_google_authenticator`) was
chosen over personal/institutional Duo, self-hosted privacyIDEA, and
Tailscale SSH check mode for 2FA on the work desktop — implemented there via
a manual runbook (standalone HM has no PAM authority), plus a new
NixOS-only `host.require2fa` scaffolding option (default `false`) for the
future server host.
**Why:** Least setup friction of everything researched (no signup, no
account of any kind, no ambiguity about free-tier feature gates), and it
removes third-party SaaS from the auth path entirely — a genuine plus given
the work desktop is a Baylor University lab machine doing ITAR/DoD-contracted
work (compliance verification with the PI/institution's IT security process
recommended independent of which technical option was chosen).
**Key sub-decisions:**
- `host.require2fa` is **NixOS-scope only** (no `homeManager` counterpart)
  — standalone-HM hosts have no PAM authority to consume it regardless.
  Wired into `security.nix` (`security.pam.services.sshd.googleAuthenticator.enable
  = config.host.require2fa`) and `network.nix`
  (`AuthenticationMethods = lib.mkIf config.host.require2fa "publickey,keyboard-interactive"`,
  `mkIf` so the key is entirely absent — not merely `false` — when unused).
  Verified inert on both current hosts before committing.
**Gotchas hit** (all on the work desktop's manual runbook — see
`modules/_assets/documentation/user/google-authenticator-non-nixos.md` for
the full troubleshooting table): Tailscale SSH interception (same as #59);
`/etc/ssh/ssh_config` (client) vs `/etc/ssh/sshd_config` (server) — a
one-letter filename mixup that fails silently rather than erroring;
stacking `pam_google_authenticator.so` above an un-removed `@include
common-auth` required both the TOTP code AND the Unix password (three
factors instead of two) until `common-auth` was commented out;
`ssh-keygen -p`/`-y` run from inside an active SSH session to the *other*
host edits/verifies that host's key, not the one presumed — caught via
unchanged file `mtime` (a real `ssh-keygen -p` always rewrites the file).
**Where:** `modules/options/hostOpt.nix`, `modules/system/{security,network}.nix`,
`modules/_assets/plans/completed/2fa-select-hosts-research.md`,
`modules/_assets/documentation/user/google-authenticator-non-nixos.md`,
contract C29.

---

### 61. Outside-fleet password+TOTP fallback — considered, not pursued
**Decision:** A password+TOTP fallback for SSH from a device without a
registered `host.trustedSshKeys` entry (needed once `PasswordAuthentication`
was disabled, decision #59) was designed — `AuthenticationMethods =
"publickey keyboard-interactive"` as alternative method-sets, PAM requiring
both the account password and TOTP on the no-key branch — then deliberately
**not implemented**.
**Why:** A standing, always-network-reachable password path (even
TOTP-gated) runs against where common practice actually points: the
industry trend is away from password fallbacks (short-lived SSH
certificates, not passwords, are the modern answer to "flexible access"),
the scenario is compound-rare (requires losing every registered device
simultaneously — the t480 also always has non-network console access), and
the original motivation (a bulk-deployment tooling wrapper needing "access
from anywhere") turned out to be orthogonal — deploying config onto a new
machine via this flake doesn't require the *existing* fleet to accept
*inbound* connections from it.
**Kept for later:** a genuine offline **break-glass** keypair (private half
on a USB drive, never on a networked device, combined with the account
password and TOTP) is architecturally different — reachable only by
physical possession, not by anything sitting on the network — and worth
building properly if a real need for this shows up.
**Where:** `modules/_assets/plans/deferred/outside-fleet-totp-auth.md`,
`modules/_assets/plans/security-hardening.md` item 9.

### 62. Floating popup windows (Firefox extension popout, Zotero dialogs) — solution found, decided against
**Decision:** Popups such as the Bitwarden popout from Firefox and Zotero's
secondary windows (Plugins Manager, item dialogs) keep tiling by default. A
working fix was built and tested, then deliberately **not adopted**.
**Why they tile:** They are ordinary top-level windows of the app's own class
and send no dialog hint (`xdgTag`/`xdgDescription` empty in
`hyprctl clients -j`), so Hyprland tiles them. There is **no common
discriminating factor**: the Firefox popout opens with the same initial title
and class as a normal Firefox window (its real title,
`Extension: (Bitwarden Password Manager) - …`, arrives only after open), and a
Zotero dialog differs from the main window only by being the second window of
its class. Static `hl.window_rule` matching therefore cannot catch them — it
sees the class/title at open time.
**What was found:** Event listeners can do it: `hl.on("window.open")` +
`hl.on("window.title")` + `hl.on("window.close")`, floating via
`hl.dispatch(hl.dsp.window.float/resize/center({ window = w }))` — Firefox
windows titled `^Extension: ` at 520×720, any Zotero window beyond the first at
900×650, each floated once. Verified live against a running Hyprland 0.55.4
with synthetic windows and via `Hyprland --verify-config`.
**Why not adopted:** The window first appears tiled, then visibly jumps (float,
resize, then center), which looks janky; and since each app needs its own
heuristic (extension-title prefix, "not the first window"), it is a pile of
per-app special cases rather than a rule — generic site login/OAuth popups
still would not match. Judged not worth the added Lua and visual glitch.
**Kept for later:** If this becomes worth fixing, revisit with the same
approach (log `openwindow` events + `hyprctl clients -j` while triggering the
popup, then extend the matchers), or look for an upstream per-app fix (a
dialog hint / `xdg-dialog` support in the app) so Hyprland floats it natively.
**Where:** `TODO.md` ("Popup windows tile…"); event API in Hyprland's Lua
stubs (`share/hypr/stubs/hl.meta.lua`).

### 63. tmux-resurrect on NixOS — repair empty-title saves, relaunch nvim/yazi from a delayed hook
**Decision:** `modules/programs/tmux.nix` ships two small helper scripts wired
through resurrect's hooks: `resurrect-fix-titles` (on `post-save-layout`, given
the new file, and on `pre-restore-all`, repairing the `last` file) and
`resurrect-relaunch-programs` (on `post-restore-all`). `@resurrect-processes`
and `@resurrect-strategy-nvim` were removed.
**Why (three independent defects, all reproduced on an isolated tmux server):**
1. **Empty pane title corrupts the save.** resurrect's save/restore read rows
   with a tab-`IFS` `read`; an empty title collapses, every later column shifts
   left (and a pid leaks in), so the directory is read from the wrong column and
   the pane restores in `$HOME` with its program lost. A blank title is sticky
   and easy to get — Claude Code blanks it on exit (reported upstream Aug 2026)
   — so a later `nvim` in that pane (nvim sets no title) saves shifted. This is
   the "pane goes back to home" symptom; yazi sets its own title, so it mostly
   escaped. Fix: insert a placeholder title (`-`) and drop the leaked column.
2. **Process restore can never match on NixOS.** `@resurrect-processes "nvim
   yazi"` (no `~`) requires the saved command to START with the name, but it is
   a store path (`/nix/store/…/bin/nvim`); `nvim` additionally carries the
   wrapper's `--cmd lua …;…` args, whose `;` breaks a re-sent command line
   (verified: the restored prompt hung in a multiline state). Fix: don't list
   them; relaunch the plain command name read from the pane-command column.
3. **keys are sent before the shell is ready.** resurrect `send-keys` the
   instant a pane exists; with ble.sh the Enter is swallowed ("-- MULTILINE --")
   if sent ~0.3 s after start but works after ~4 s. Fix: relaunch after a 3 s
   delay, only into panes now sitting at a plain shell (so nothing runs twice).
**Verified:** end-to-end on a separate tmux server (`-L`) with the generated
config: a blank-titled pane running nvim in `~/.nix`, a yazi pane in `~/.ssh`
and a plain shell all saved cleanly and auto-restored in the right directories
with nvim/yazi running; an old corrupted save (copy of a real one) was repaired
by the pre-restore hook.
**Not done / caveats:** no `Session.vim` (nvim sessions) support — the config
has no session plugin; nvim comes back as a fresh `nvim` in its directory.
Fixed 3 s delay, not readiness polling (a very slow shell start could still
miss). Not relaunched: `claude` (saved as `claude --continue`), other programs.
Upstream resurrect in nixpkgs is a 2022 snapshot; a newer plugin might fix #1
natively. Community workarounds for #2 elsewhere use `~nvim` matches or `sed`
hooks that strip the store prefix and `--cmd` args.
**Where:** `modules/programs/tmux.nix` (`resurrectFixTitles`,
`resurrectRelaunch`); NixOS Discourse thread "How to get tmux resurrect to
restore neovim sessions"; Claude Code issue on blanked terminal titles.

---

## Appendix — decision source index

| # | Decision | AGENTS.md | TODO.md | Skill | Doc |
|---|---|---|---|---|---|
| 1 | Aspect modules | Rule 1 | Phase 1 | domain-classifier | — |
| 2 | Path agnosticism | Rule 2 | Bootstrap | assets-lib | — |
| 3 | Scope separation | Rule 3 | Phase 1/2 | domain-classifier | — |
| 4 | Rule 4 self-containment | Rule 4 | Phase 2.5 | — | this doc #24 |
| 5 | Host flags | §4 | stretch hosts | — | — |
| 6 | 2-level registry + groups | — | Phase 2.5 groups | — | module-contracts |
| 7 | hardwareConfig wrap | — | Phase 2.5 | assets-lib, flake-validator | — |
| 8 | main lean-down | — | Phase 2.5 | — | module-contracts |
| 9 | nix.settings/gc in main | — | Phase 2.5 | — | maintenance §5 |
| 10 | user-scope placement | — | Phase 2.5 | — | module-contracts |
| 11 | docker removal | — | Phase 2.5 | — | — |
| 12 | provisioning tiers | — | Phase 2.5 wlctl | package-provisioning | — |
| 13 | stdenv.hostPlatform | — | (2026-08-11) | — | — |
| 14 | HM release pin | — | (2026-08-11) | — | maintenance §3 |
| 15 | _lib helpers | Rule 2 | Phase 2.5 | assets-lib | — |
| 16 | theme path indirection | — | Phase 3 zero-baseline | — | module-contracts |
| 17 | theme not services.state | — | Phase 3 | — | this doc #17 |
| 18 | GTK palette-only | — | Phase 3 GTK contract | — | ghostty-transparency |
| 19 | interaction-watch | — | otter Phase 1 | — | this doc #19 |
| 20 | pkill -x dismiss | — | otter Phase 1/2 | — | this doc #20 |
| 21 | ghostty ownership | — | Phase 2.5 | — | module-contracts |
| 22 | PATH strategy | Rule 4 | Phase 3 bulk | — | module-contracts |
| 23 | UWSM tracking | — | Phase 3 bulk | — | module-contracts |
| 24 | Rule 4 Hybrid | Rule 4 | otter Phase 2 | — | this doc #24 |
| 25 | config.toml tokens | — | otter port | — | this doc #25 |
| 26 | weather/otter-open PATH | Rule 4 | otter Phase 3 | — | module-contracts |
| 27 | validation gates | — | validation sections | flake-validator | — |
| 28 | git dirty-tree gate | — | Bootstrap | flake-validator | maintenance §2 |
| 29 | hash gate closed | — | Phase 2.5 | — | — |
| 30 | legacy snapshot | — | Phase 2.5 | — | — |
| 31 | _assets tracking | — | Phase 2 | assets-lib | — |
| 32 | shell integrations off | — | Bootstrap | flake-validator | — |
| 33 | frozen items | — | stretch/Phase 3 | — | this doc #33 |
| 34 | adaptive nvim framework | — | research workflow | — | module-contracts C21 |
| 35 | obsidian.nvim legacy_commands + keymaps | — | research workflow | — | research.md |
| 36 | blink-cmp-bibtex trigger override | — | research workflow | — | research.md |
| 37 | BibTeX auto-discovery glob | — | research workflow | — | research.md |
| 38 | research group | — | research workflow | — | module-contracts C16 |
| 39 | research aspect redundancy cleanup | — | research workflow | — | research.md, module-contracts C21 |
| 40 | vault root workspace + templates | — | research workflow | — | research.md |
| 41 | BibTeX hierarchical walk | — | research workflow | — | research.md |
| 42 | no Podman/Docker | — | sandbox | — | sandbox.nix, vm-sandbox-integration.md |
| 43 | sandbox infrastructure | — | sandbox | — | sandbox.nix, module-contracts |
| 44 | Noctalia Shell replaces hand-rolled stack | — | Noctalia migration | — | module-contracts C23 |
| 45 | Foot replaces ghostty (stable) | — | Noctalia migration | — | module-contracts C22 |
| 46 | 3-host split | — | Noctalia migration | — | module-contracts host wiring |
| 47 | Terminal abstraction via `config.terminal.*` (merged pattern → SUPERSEDED) | Rule 2 | _lib elimination | — | module-contracts C22 |
| 48 | UPower for battery status | — | Noctalia migration | — | module-contracts C27 |
| 49 | `--class` → `--app-id` migration (foot) | — | Noctalia migration | — | module-contracts C5 |
| 50 | Showoff ported to terminal abstraction | — | Noctalia migration | — | module-contracts C18 |
| 51 | TUI apps inherit terminal colors, no templates needed | — | Noctalia migration | — | noctalia-guide.md §4 |
| 52 | Terminal/dev theming: Approach A + noctalia-theme-sync | — | Noctalia migration | — | module-contracts C24-C26 |
| 53 | Options module pattern — auto-wiring defaults (Option A, supersedes original) | Rule 2 | _lib elimination | — | module-contracts C14 |
| 54 | `lib.getExe` / `lib.getExe'` replaces `${pkgs.<name>}/bin/<name>` | Rule 2 | _lib elimination | — | module-contracts C22 |
| 55 | `mimeDefaults.nix` merged into `mime.nix` (single file, dual scope) | Rule 1 | Option A cleanup | — | module-contracts C4, C16 |
| 56 | Host option scaffold — dual-scope `host.*`, shared let-in defaults | §4 | wsl-linux-hosts plan | options-architecture | module-contracts C28 |
| 57 | WSL interop shims (vendored win32yank, native wslview) | Rule 4 | wsl-linux-hosts plan | package-provisioning | module-contracts C28 |
| 58 | PAM faillock + sysctl hardening batch | — | — | — | security-hardening.md §4/§6 |
| 59 | `host.trustedSshKeys` + disable password auth | §4 | — | options-architecture | module-contracts C29, security-hardening.md §1-2 |
| 60 | Google Authenticator TOTP 2FA + `host.require2fa` scaffold | §4 | — | options-architecture | module-contracts C29, completed/2fa-select-hosts-research.md, google-authenticator-non-nixos.md |
| 61 | Outside-fleet fallback auth — considered, not pursued | — | — | — | deferred/outside-fleet-totp-auth.md |
| 62 | Floating popups (Firefox extension popout, Zotero dialogs) — solution found, decided against | — | TODO.md | — | decisions #62 |
| 63 | tmux-resurrect on NixOS — empty-title save repair + delayed nvim/yazi relaunch | — | TODO.md | — | tmux.nix |
| 64 | Flatpak scaling via user overrides (ParaView/FreeCAD Wayland, Steam host scale) | — | TODO.md | — | flatpak.nix |
| 65 | Flatpak app registry — one module per app, auto-wired into mime/hyprland/overrides | — | TODO.md | — | flatpakOpt.nix, programs/flatpak/ |
| 66 | Power policy — idle ladder (AC vs battery), lid suspend, 60 Hz + Wi-Fi saving on battery | — | TODO.md | — | power.nix, hyprland.nix |
| 67 | nixos-26.11 upgrade fixes (ltex-ls-plus, portal unit shadow) | — | — | — | decisions #67 |
| 68 | termfilechooser: terminal via config `env=`, not wrapper export | — | — | — | termfilechooser.nix |
| 69 | Distrobox + rootless Podman for old-userland GUI apps (BCML) | — | — | — | distrobox.nix |
| 70 | `newKernel` specialisation (linuxPackages_latest) to test Panther Lake GPU hangs; tested, not fixed, removed | — | — | — | this doc #70 |
| 71 | Flatpak home isolation — global `!home;!host;!xdg-desktop` override, per-app `sharedDirs` grants | — | TODO.md | — | flatpakOpt.nix, flatpak.nix |
| 72 | GUI session PATH on Ubuntu 26.04 (Wayland GNOME) via `environment.d/99-nix-path.conf` | — | TODO.md | — | hosts/derivations/work.nix |
| 73 | RDP client = Remmina (nixpkgs), profiles seeded once from `remoteDesktop.targets` | — | TODO.md | — | remmina.nix, remoteDesktopOpt.nix |

### 64. Flatpak apps: scaling fixed via user flatpak overrides, not wrappers
**Decision:** `modules/programs/flatpak.nix` (`homeManager.flatpak`) renders
`~/.local/share/flatpak/overrides/<app-id>` from an attrset. ParaView and
FreeCAD (Qt) are forced to native Wayland (`QT_QPA_PLATFORM=wayland`,
`!x11;!fallback-x11`); Steam (CEF, X11-only) gets
`STEAM_FORCE_DESKTOPUI_SCALING=<host.display.scale>` only when the scale != 1.0.
Hyprland also sets `xwayland.force_zero_scaling = true` so X11 clients are not
blur-upscaled.
**Why:** all three are hand-installed flatpaks, so Nix package wrappers do not
apply; overrides are the same mechanism as Zotero's. Apps with their own module
(Zotero) keep their override there.
**Revisit if:** the ParaView/FreeCAD 3D view misbehaves on Wayland (relax to
`fallback-x11` + `QT_SCALE_FACTOR=<scale>`), or Steam ignores the env var
(use a `.desktop` `Exec` with `-forcedesktopscaling`).

### 65. Flatpak app registry — one self-contained module per app
**Decision:** hand-installed flatpak apps are described by `flatpak.apps.<app-id>`
(`modules/options/flatpakOpt.nix`). Each app has one module in
`modules/programs/flatpak/` setting only its entry (overrides, mimeTypes,
Hyprland windowRules, desktopEntry, notes). Generic consumers — the renderer
`programs/flatpak/flatpak.nix`, `homeManager.mimeDefaults`, `homeManager.hyprland`
— iterate the registry; none names an app. `modules/groups/flatpaks.nix`
(`flatpakGroup`) is the easy-to-attach core stack, split into category subgroups
(engineering, games, media, office) that a host can also take individually.
**Why:** quirks were being debugged per app (blurry Xwayland, dialogs at 0,0,
transparent custom frame) and recorded as hard references in shared configs
(mime.nix, hyprland.nix) that applied on every host whether or not it wanted the
app. Now importing the app module is the single switch; removing it removes every
trace (verified by dropping `flatpakOnlyoffice` and diffing the generated files).
**Scope limit:** installation stays manual (decided against a helper script and
against nix-flatpak: the registry only holds settings). `programs/` proper is
Nix-managed packages; `programs/flatpak/` is hand-installed apps.
**Revisit if:** installs should become declarative (nix-flatpak or a
`flatpak-sync` helper reading the registry), or the central nixos custom-MIME
XML should move into per-app `nixos.*` modules.

### 66. Power policy — the laptop used to never sleep
**Decision:** `modules/system/power.nix` (nixos + homeManager) owns the idle
ladder and lid policy. `hypridle.conf` drives `idle-action`:
- AC: `showoff` idle screen (5 min). No screen-off, no lock, no suspend.
- Battery: screen off (10 min) → suspend (30 min). No lock, no `showoff`.
  Suspend is skipped if any logind session is `Remote=yes` (SSH).
- (`idle-action dim|undim` still exist but no listener uses them — the dim step was dropped.)
- Lid (logind): `HandleLidSwitch=suspend` (battery, no external), `ExternalPower`
  and `Docked` = `ignore` (SSH + external monitor keep working).
- `hyprland.nix` runs the internal panel with VRR (`vrr = 1` on `eDP-1`, also
  in `panelScript`): the panel refreshes only when content changes, so an idle
  desktop idles at the panel's low rate with no mode switch. (A 60 Hz-on-battery
  mode switch + AC watcher was tried first and dropped: it blanks the screen on
  every plug/unplug.) Wi-Fi power saving moved to TLP (`WIFI_PWR_ON_BAT=on`);
  the NetworkManager `powersave=false` override was removed.
**Why:** measured root cause of poor battery life — Noctalia idle
screen-off/lock disabled, hypridle only ran the animated `showoff` screensaver,
the lid was ignored in every state (an earlier SSH-driven change), and nothing
ever suspended (0 suspends in `suspend_stats`). The platform only offers `s2idle`
(normal for this Intel Ultra part); TLP/EPP/platform profile were already sane.
**Gotchas found:** this Hyprland rejects plain `hyprctl dispatch dpms off` (Lua
config) — use `hyprctl dispatch 'hl.dsp.dpms({ action = "off", monitor = "eDP-1" })'`.
The earlier lid script had that bug (panel never blanked on lid close, no external).
**Revisit if:** idle drain is still high after this (check `powertop`, SLP_S0
residency after an s2idle cycle), or a lock step is wanted.

### 67. nixos-26.11 upgrade fixes (ltex-ls, xdg-desktop-portal)
**Decision:** (1) `ltex-ls` was removed from nixpkgs (archived upstream 2026-04-12);
nvim now uses `ltex-ls-plus` with the lspconfig server `ltex_plus` (settings key
stays `ltex`). (2) xdg-desktop-portal 1.22 ships `Requisite=graphical-session.target`,
which never activates in this non-UWSM session (#23), so the portal failed with
"Dependency failed" and `switch-to-configuration` exited 4. `homeManager.hyprland`
now installs a user unit that shadows the packaged one minus that line.
**Why a full unit:** `Requisite=` in a drop-in does NOT clear the packaged value.
**Revisit if:** graphical-session.target is made to activate (e.g. HM hyprland
`systemd.enable`), then the shadow unit can be deleted.

### 68. termfilechooser: set the terminal with config `env=`, not in the wrapper
**Decision:** `homeManager.termfilechooser` passes the terminal through the
portal config's `env=TERMCMD=...` line. The wrapper script only pins `PATH` for
yazi and then `exec`s the packaged `yazi-wrapper.sh`.
**Why:** in xdg-desktop-portal-termfilechooser >= 1.5 the *daemon* expands
`$TERMCMD` (default `kitty --title 'termfilechooser'`) and hands it to the wrapper
as argv. An `export TERMCMD=...` inside our wrapper runs too late and is ignored,
so every portal dialog (Firefox uploads, flatpak file pickers, Ares) failed with
`kitty: command not found` / `Backend call failed: Operation not permitted` and no
window ever appeared.
**Gotchas:** the daemon reads its config only at startup — after a rebuild run
`systemctl --user restart xdg-desktop-portal-termfilechooser`. Test the portal
without an app: `busctl --user call org.freedesktop.portal.Desktop
/org/freedesktop/portal/desktop org.freedesktop.portal.FileChooser OpenFile
ssa{sv} "" "test" 0` should open a `termfilechooser`-class foot window; failures
land in `journalctl --user`.
**Revisit if:** the package changes how `TERMCMD` is handled (check the man page,
`xdg-desktop-portal-termfilechooser(5)`).

**Addendum (shared identity):** the chooser window's app-id and size live in ONE
option, `fileChooser.{class,size}` (`options/fileChooserOpt.nix`). The portal
dialog (termfilechooser.nix), the Super+E binding and the Hyprland
float/center/size rule (hyprland.nix) all read it, so Super+E opens the same
yazi window, same class and size, as an app's file dialog.

### 69. Distrobox + rootless Podman for old-userland GUI apps (BCML)
**Decision:** `modules/programs/distrobox.nix` enables rootless Podman (system scale)
and installs distrobox (user scale), wired into the workstation host. Container
definitions are `distrobox assemble` manifests kept beside what they serve
(BCML: `~/Documents/games/roms/botw/bcml-box/`), created by hand, not at switch.
**Why:** BCML (Cemu BOTW mod loader) is a Qt WebEngine GUI. On the host its pip
wheel's bundled Chromium 87 crashes at startup (SIGTRAP, before any logging; all
flag combinations tried), nixpkgs 26.11 dropped Qt5 WebEngine and python <=3.10,
BCML 3.1.x needs numpy 1.19 (python <=3.8), and a pinned-old-nixpkgs flake could
not rebuild PyQt5 outside the binary cache. A matching old userland in a container
sidesteps all of that. The container gets a private `$HOME` (BCML config stays out of the
real `~`), but distrobox is NOT a sandbox: it still exposes the whole host home. BCML uses
`~/Documents/games` and the Cemu flatpak data/config dirs (it writes its
graphic pack into Cemu's `graphicPacks/`). If real isolation is wanted, use a plain
`podman run` with explicit `-v` mounts instead of distrobox.
**Revisit if:** nixpkgs regains a working Qt5 WebEngine, or BCML moves off Qt.

### 70. `newKernel` specialisation (linuxPackages_latest) to test Panther Lake GPU hangs
**Decision:** `modules/system/kernel-test.nix` adds `specialisation.newKernel` running
`pkgs.linuxPackages_latest` (7.3.7 at time of writing) as a second systemd-boot entry.
The default entry stays on nixpkgs' default kernel (`linux_default` = LTS 6.18); nothing
in the config pins or depends on a kernel version (no out-of-tree modules, no ZFS).
**Why:** Cemu (BOTW, Vulkan) hangs the Arc B390 render engine ~10 s into the game
(`xe ... Engine reset / Timedout job ... in cemu`, Cemu: `VK_ERROR_DEVICE_LOST`, -4),
with both the flatpak's Mesa 26.2.8 and the host's 26.3.1; `vkcube` is fine. Panther Lake
is new hardware and `xe` fixes land in mainline first; LTS only gets selected backports.
**Evaluate:** boot the "Specialisation newKernel" entry, run Cemu on Vulkan, check
`journalctl -k -b | grep "Timedout job"`. Fixed -> make the kernel the default (or pin
`linux_7_x`, since `latest` drifts); not fixed -> delete the module and its host line.
**Revisit if:** a 6.18.y update or Mesa release fixes it, or the hang is reported upstream.
**Result (2026-12-04): NOT fixed.** Booted `newKernel` (7.3.7): Cemu/Vulkan still hangs
~16 s in (`vkWaitForFences: Returned unhandled error -4`, `xe ... Engine reset ... Timedout
job ... in cemu`). Hang reproduces on kernel 6.18.66 and 7.3.7 and Mesa 26.2.8 (flatpak) and
26.3.1 (host); `vkcube` is fine, so it is Cemu's workload on this GPU, not a kernel/Mesa-version
regression. Other 7.3.7 checks clean (no failed units, Wi-Fi/BT/audio fine; `ucsi_acpi` USB-C
errors also occur on 6.18 boots). The specialisation is kept only as an optional boot entry;
the default entry is unchanged. Remaining options: OpenGL (works, Intel shadow glitch), or file
the xe devcoredump upstream.
**Removed (2026-12-04):** the `newKernel` specialisation module was deleted; preference is to
stay on nixpkgs' default (LTS) kernel unless there is a concrete reason not to. The finding
above stands as the record.

### 71. Flatpak home isolation — every flatpak keeps its data in `~/.var/app`
**Decision:** the registry renders `~/.local/share/flatpak/overrides/global` from
`flatpak.globalOverrides` (`modules/options/flatpakOpt.nix`), defaulting to
`filesystems=!home;!host;!xdg-desktop;`. It applies to every flatpak, including ones
installed later without a registry module. Apps that open user files (ParaView,
FreeCAD, OnlyOffice) re-grant `flatpak.sharedDirs` in their own override; the default
list is `~/Documents ~/Downloads ~/Pictures ~/Projects`, and a host replaces it to add
its own folders (`work`: + `~/SPHriction3D`, `/mnt/data_hdd`). Applies to every host
that loads the `options` group (workstation and `work`).
**Why:** the user wants a bare home. With home access, Zotero created `~/Zotero` (15 GB)
and `~/.zotero` on the old Ubuntu install. Without it, flatpak bind-mounts the app's
`persistent=` paths from `~/.var/app/<id>/`, so the same data lands there. The
workstation only stripped home from Zotero (per app); a global default also covers
`host` (FreeCAD, OnlyOffice, Ares) and `xdg-desktop:create` (Azahar would create
`~/Desktop`). ParaView's built-in Qt file dialog does not use the FileChooser portal, so
it can only see granted folders; FreeCAD/OnlyOffice get the same list for consistency.
**Trade-off:** an app opening a file outside `sharedDirs` needs a grant in its module (or
the portal file picker, where the app supports it). Flatpak silently skips grants that do
not exist, so one default list serves hosts without some of those folders.
**Revisit if:** an app needs home for a real feature (e.g. Zotero Better BibTeX
auto-export into a vault folder → grant that folder in `zotero.nix`), or installs become
declarative (#65).

### 72. GUI session PATH on non-NixOS GNOME — `environment.d/99-nix-path.conf`
**Decision:** the `work` host (standalone HM on Ubuntu 26.04) writes
`~/.config/environment.d/99-nix-path.conf` with
`PATH=<profileDirectory>/bin:/nix/var/nix/profiles/default/bin:$PATH`.
**Why:** on the old Ubuntu 22.04 the desktop ran an X11 session, whose `Xsession` sources
`/etc/profile` → `/etc/profile.d/nix.sh`, so every GUI-launched program had the Nix
profile on PATH. Ubuntu 26.04's GNOME is Wayland-only and `gnome-session` is a binary
started by systemd: no login shell, so GNOME Shell and everything it launches got the
bare systemd PATH. Symptom: Super+T (`kitty -e tmux new-session -A -s main`) started a
tmux server without Nix on PATH; plugin scripts that call `tmux` by name
(vim-tmux-navigator, resurrect, continuum, yank) silently bound nothing, while plain
`bind` lines in tmux.conf worked. Reproduced on an isolated `tmux -S` server.
**Why not `systemd.user.sessionVariables.PATH`:** HM writes it to `10-home-manager.conf`,
and systemd reads `/etc/environment` as `99-environment.conf`; Ubuntu's sets an absolute
`PATH=` there, which replaces ours. `99-nix-path.conf` sorts after it (verified with
`30-systemd-environment-d-generator`). Needs a re-login.
**Revisit if:** another standalone-HM desktop host appears (move this into a shared
`host.isNixos = false` module), or HM's genericLinux target starts handling PATH itself.

### 73. RDP client on the workstation — Remmina, profiles seeded once
**Decision:** `homeManager.remmina` (`modules/programs/remmina.nix`) installs nixpkgs'
Remmina and, for each `remoteDesktop.targets.<name>` (`options/remoteDesktopOpt.nix`,
set by the host), seeds `~/.local/share/remmina/<name>.remmina` only if it is missing
and adds a `Remote: <label>` launcher entry. The workstation targets the work
desktop's GNOME Remote Login (`eli.tail918a2f.ts.net`, over Tailscale), the backup GUI
next to SSH. Server-side setup is manual: `user/remote-access.md`.
**Why Remmina, not FreeRDP:** nixpkgs' FreeRDP 3.33 is built without the SDL client,
so only `xfreerdp` exists: X11 → Xwayland → blurry under the 1.5× Hyprland scale, and
credential/certificate prompts only in a terminal (unusable from the launcher).
Remmina is Wayland-native GTK with GUI dialogs.
**Why seeded, not linked:** Remmina rewrites its profile files (window size, last
settings), so a read-only Home Manager symlink would break it — same app-owned-file
situation as the flatpak registry's `notes`. Trade-off: editing a target in the flake
does not update an existing profile; delete the file to re-seed.
**Passwords:** the workstation has no secret service (no gnome-keyring), so Remmina
asks each time; `user` defaults to null (asks for the username too).
**Revisit if:** nixpkgs ships the SDL FreeRDP client, or a keyring is added.
