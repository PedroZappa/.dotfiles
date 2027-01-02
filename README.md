# zedro-dotfiles

Shell, editor, terminal, desktop, color, and OpenCode agent configuration for
Linux (Omarchy / Arch / Hyprland) and macOS, plus the scripts that tie them
together.

___

## Table o'Contents

- [Clone](#clone)
- [Bootstrap with `make install`](#bootstrap-with-make-install)
- [Arch-only full installer](#arch-only-full-installer)
- [Verification](#verification)
- [Global color system (Zedro Dracula)](#global-color-system-zedro-dracula)
- [Shell (zsh)](#shell-zsh)
- [Editors](#editors)
- [tmux](#tmux)
- [Terminals and Linux desktop](#terminals-and-linux-desktop)
- [OpenCode agents and vault tooling](#opencode-agents-and-vault-tooling)
- [Utility configs](#utility-configs)
- [Interactive menus and scripts](#interactive-menus-and-scripts)
- [Known legacy and inert files](#known-legacy-and-inert-files)

___

## Clone

```sh
git clone git@github.com:PedroZappa/.dotfiles.git ~/.dotfiles
git submodule update --init --recursive --progress

# later, to update the pinned submodules
git submodule update --remote --merge
```

Submodules: `scripts/zemoji` (`zEmoji_Picker`) and `scripts/env/zEnv_projects`.

## Bootstrap with `make install`

`scripts/setup.sh` is the idempotent installer for Linux and macOS:

```sh
make install ARGS=--dry-run   # preview every action
make install                  # link configs, write OS-local git config, install hooks
```

What it does:

- **Home dotfiles:** links `.clang-format`, `.editorconfig`, `.gdbinit`,
  `.gitconfig`, `.mcphost.json`, `.tmux.conf`, `.vimrc`, `.zshenv`, `.zshrc`.
- **XDG configs:** links `atuin`, `bat`, `btop`, `fzf`, `ghostty`, `kitty`,
  `nushell`, `nvim`, `spotify-player`, and `starship.toml` into `~/.config/`.
- **Rex:** links `rex/init.lua` and the generated `rex/zedro-dracula.conf` into
  `~/.config/rex/`; on macOS, links Rex.app's bundled `rex` CLI into
  `~/.local/bin/rex` ahead of Homebrew's unrelated Perl `(R)?ex` package.
- **Linux desktop:** links `eww`, `hypr`, `waybar`, and
  `omarchy/zedro-dracula` → `~/.config/omarchy/themes/zedro-dracula`.
- **OpenCode:** links `AGENTS.md`, `opencode.json`, `cli.json`, `agents/`,
  `commands/`, `skills/`, and generated `themes/` into `~/.config/opencode/`,
  and `scripts/opencode/project-usage.mjs` → `~/.local/bin/project-usage`.
  `opencode/cli.json` selects the generated theme with
  `"theme": { "name": "zedro-dracula", "mode": "dark" }`; host-specific CLI
  overrides can be supplied via `OPENCODE_CLI_CONFIG_CONTENT`.
- **Private agent memory:** clones `git@github.com:PedroZappa/agent-memory.git`
  into `~/.local/share/opencode/agent-memory` when SSH access works, and links
  its `files/` directory to `~/.local/share/opencode/files`. Without access,
  public dotfiles still install cleanly.
- **Local Git config:** writes `~/.gitconfig.local` with the OS-appropriate
  credential helper (`osxkeychain` on macOS, `cache` on Linux) only if absent;
  the tracked `.gitconfig` includes it.
- **Hooks & sync:** creates the zsh cache directory, installs Git `pre-commit`
  and `pre-push` hooks, renders the memory-repo secret-audit hook, and installs
  the periodic memory-sync timer (systemd user timer on Linux, LaunchAgent on
  macOS).

Existing real directories are skipped, and an existing local
`~/.config/opencode/opencode.json` is preserved on consumer machines.
`~/.zprofile` is machine-local and intentionally not linked.

## Arch-only full installer

`scripts/arch/build.sh` is an optional Arch/Omarchy installer that updates
submodules and runs `zap.sh`, `tmux.sh`, `sym.sh`, `yay.sh`, `gdm.sh` (when GDM
is present), and `chsh.sh`. It installs system packages with `yay` or
`omarchy pkg add`, so review it before running. `scripts/arch/sym.sh` can be
run on its own for symlinks only (bash 4+, backs up replaced files to
`~/.dotfiles_bak/<timestamp>`); it also links `code/settings.json`, `posting/`,
and `.lnav`, which `make install` does not touch.

## Verification

```sh
make help                 # list all Makefile targets
make check                # full gate
make test                 # scripts/*/*.test.sh regression tests
make check-colors         # fail on generated color config drift
make check-secrets        # OpenCode credential hygiene and public/private split
make check-memory         # audit staged changes in private agent-memory
make check-memory-layout  # verify private memory is not a gitlink in .dotfiles
make pull-diag            # diagnose pull/merge state on this machine
```

`make check` runs `test`, `check-colors`, `check-secrets`, `check-memory`,
`check-memory-layout`, and `git diff --check`. `scripts/compile.test.sh` and
`scripts/opencode/vault-wizard.test.mjs` sit outside the `scripts/*/*.test.sh`
glob and are run directly.

`make pull-diag` prints branch status, upstream divergence, `pull.ff` /
`merge.ff` / `submodule.recurse` configuration, and submodule state to
diagnose `git pull` failures on another machine. It refreshes tracking refs
with `git fetch --prune` but never changes the working tree or index.

## Global color system (Zedro Dracula)

`colors/zedro-dracula.toml` is the single source of truth for every color in
this repo: the Dracula base palette, black-surface/neon UI accents, and the 16
ANSI terminal colors. Templates in `colors/templates/` are rendered by
`scripts/colors/generate.py` into:

- `scripts/colors.sh` — exported `ZD_*` tokens and truecolor legacy ANSI names
- `.tmux.conf` — generated `zd_*` palette variable block (refreshed in place)
- `nvim/lua/zedro/palette.lua`, `scripts/opencode/wizard-colors.mjs`
- `starship.toml`, `kitty/kitty.conf`, `kitty/dracula.conf`, `kitty/diff.conf`
- `hypr/colors/dracula.conf`
- `eww/eww.scss`, `waybar/style.css`, `gtk/gtk-{3,4}.0/gtk.css`
- `fuzzel.ini`, `fuzzel/fuzzel.ini`, `fzf/fzf.conf`
- `btop/themes/zedro-dracula.theme`, `zed/themes/dracula.json`
- `rex/zedro-dracula.conf` — Ghostty-format palette imported by Rex
- `omarchy/zedro-dracula/colors.toml` — built by `scripts/colors/omarchy_theme.py`
  from the base template plus per-key overrides in
  `colors/omarchy-theme-overrides.toml`
- `opencode/themes/zedro-dracula.json` — built by `scripts/colors/opencode_theme.py`
  from the system-derived terminal palette plus per-token overrides in
  `colors/opencode-theme-overrides.toml` (select with `theme.name = "zedro-dracula"`
  in `~/.config/opencode/cli.json`)

`ghostty/config` is hand-maintained but validated against the same ANSI 16 map.

```sh
make colors                              # regenerate after editing the TOML
make check-colors                        # fail on drift or off-palette literals
python3 scripts/colors/generate.py --list  # list generated targets
```

Both themes start from the global palette and accept a separate override layer
that is applied before the theme consumer reads it. Override values are palette
token references (`"accent.purple"`), hex literals from `zedro-dracula.toml`, or
(for Omarchy's two border keys) Omarchy gradient/rgba strings. Unknown keys,
unknown paths, and off-palette values fail `make colors` closed.

**OpenCode TUI theme** (`colors/opencode-theme-overrides.toml`):

- `scripts/colors/opencode_theme.py` reproduces OpenCode's `system` derivation
  from the terminal palette, then applies your overrides to
  `opencode/themes/zedro-dracula.json`.
- Add dotted paths to V2 theme tokens (relative to `base`, or prefixed with
  `base.` / `dark.`), for example `"syntax.keyword" = "accent.purple"` or
  `"background.raised.base" = "base.bg"`.
- Run `make colors`; OpenCode watches the theme file and reloads live (use
  `/themes` if needed). `theme.name = "zedro-dracula"` must be set in
  `~/.config/opencode/cli.json`.

**Omarchy OS-level theme** (`colors/omarchy-theme-overrides.toml`):

- `scripts/colors/omarchy_theme.py` renders the base `colors.toml` and applies
  your overrides to `omarchy/zedro-dracula/colors.toml`.
- Keys are any resolved `omarchy-theme-color --all` name, for example
  `"accent" = "accent.purple"`, `"color4" = "accent.purple"`, or
  `"hyprland_active_border" = "purple green 45deg"`.
- Omarchy only fills unset aliases, so override both a semantic key and its ANSI
  counterpart when you want them to move together (`accent` and `color4`).
  `color0`, `color7`, and `cursor` are always recomputed from `background`,
  `foreground`, and `bright_foreground` — override those controlling keys.
- Run `make colors`, then `omarchy theme set zedro-dracula` to bake the palette
  into the desktop's configs.

`.zshenv` exports `FZF_DEFAULT_OPTS_FILE` so every fzf menu uses the generated
palette. `scripts/tmux/choose-project.sh` inherits that palette; named-color
consumers (`nushell`, `weechat`, `mc`, `bat`, `spotify-player`) inherit from the
ANSI 16 map.
`scripts/colors/colors.test.sh` (part of `make check`) checks generated drift,
rejects off-palette hex literals in active configs, verifies that both override
layers fail closed, and loads the palette in Neovim, kitty, ghostty, tmux,
starship, fzf, and `omarchy-theme-color` when those tools are available (skipping
host-specific checks otherwise, so `make check` runs on macOS).

## Shell (zsh)

`.zshenv` stays minimal: XDG directories, `DOTFILES`/`SCRIPTS`, tool paths,
`EDITOR=nvim`, `PAGER=bat`, `TERMINAL=ghostty`, `FZF_DEFAULT_OPTS_FILE`, and
sources `scripts/env/obsidian.sh` and `scripts/env/ztimer.sh`.

`.zshrc` provides:

- **zap** plugins: `zsh-autosuggestions`, `supercharge`, `zsh-autopair`,
  `zsh-history-substring-search`, `zsh-you-should-use` (deferred until the
  first command), `zap-zsh/completions`, `sudo`, `web-search`,
  `zsh-vi-mode`, and `zsh-syntax-highlighting` loaded last. Plugins are
  installed by `scripts/arch/zap.sh`.
- **Lazy `nvm`** (loads on first `nvm` call), cached `compinit` dump at
  `$XDG_CACHE_HOME/zsh/.zshcompdump-$ZSH_VERSION`, XDG history at
  `$XDG_CACHE_HOME/zsh/history`, and custom `_arduino-cli` completion from
  `completion_zsh/` on `fpath`.
- **Starship** prompt (`starship.toml`), with fallback to `ZSH_THEME="refined"`;
  `atuin` shell history and `fzf` keybindings (`^F`) when installed; zoxide and
  eza detected automatically.
- **Banners off by default:** `DOTFILES_BANNERS` defaults to `0` in `.zshenv`;
  set `DOTFILES_BANNERS=1` to opt into `fastfetch`, `greet`, and `zshcow`
  (cowsay-fortune) in real interactive terminals.
- **On-demand secret loading:** `OBSIDIAN_API_KEY` is not sourced globally.
  Store it in the macOS Keychain with
  `security add-generic-password -a "$USER" -s obsidian-api-key -w`, then run
  `load-obsidian-key && mcphost` when a tool needs it. `.mcphost.json` reads
  `${env://OBSIDIAN_API_KEY}`.

Notable commands and aliases:

| Command | Purpose |
| --- | --- |
| `zmux` / `xmux` | Create or kill tmux workspaces (`scripts/tmux/zmux-init.sh`, `zmux-kill.sh`) |
| `ghw` / `ghactions` | Live coloured GitHub Actions watcher (`scripts/zsh/gh-runs.sh`, `gh-runs.awk`) |
| `pu` (`^Xu` widget) | OpenCode project-usage status/sync (`scripts/zsh/project-usage.zsh`) |
| `zd-ui` | Status-bar icon/separator picker (`scripts/zd-ui/zd-ui.py`) |
| `zemoji` / `update_env` | Launch the `zemoji` and `zEnv_projects` submodule apps |
| `strudel-updates` | Check Strudel packages for updates |
| `sstream` / `rstream` | Send or receive ffmpeg RTP audio streams |
| `toolsman`, `greet`, `zshcow`, `toppy`, `kill-screenrec` | Banner, ASCII-art, command-frequency, and screen-recorder helpers |
| `v`, `sv`, `vc`, `nvc`, `ccw`, `macgrind` | Neovim, compiler warnings, and Docker Valgrind shortcuts |
| `ga`, `gap`, `gst`, `gc`, `gp`, `gl`, `gls`, `glgg`, `gm`, … | Git shortcuts |

## Editors

- **Neovim (`nvim/`):** active editor. `init.lua` loads
  `zedro.core.{global,options,autocmd,macros}`, `zedro.lazy` (lazy.nvim, pinned
  by `lazy-lock.json`), and centralized `zedro.core.mappings`. Plugin specs
  live in `nvim/lua/zedro/plugins/` (42header, ccc, hardtime, markdown-preview,
  markdown-toc, mini, nvim-devdocs, qt, rest, vim-be-good, vim-table-mode,
  vim-tidal, web-tools); feature helpers in `zedro/funkz/` (commenter, commiter,
  dap, doxygen, puller). Includes generated `palette.lua`, `color_var.lua`,
  ftplugins, queries, spell files, `.stylua.toml`, and `.luarc.json`.
  `make nvim-bench` profiles startup; `scripts/nvim/*.test.sh` checks dashboard
  headers, Strudel/vault dashboard entries, and centralized keymaps.
- **Zed (`zed/`):** `settings.json` and generated `themes/dracula.json`.
- **VS Code (`code/settings.json`):** linked by `scripts/arch/sym.sh`.
- `.vimrc`, `.bashrc`, and `.bash_aliases` are comment-only/empty compatibility
  placeholders; `setup.sh` links `.vimrc` but there is no Vim or Bash setup to
  maintain.

## tmux

`.tmux.conf` loads `~/.config/tmux/omarchy.conf` if present, then applies:

- The generated `zd_*` palette block and global status bar (session/host,
  window tabs, network, battery, user, clock) plus pane-border titles with
  `@pane_alert` markers from `scripts/tmux/opencode-alert.sh`.
- **TPM** plugins at the end of the file: `tmux-plugins/tpm`,
  `tmux-plugins/tmux-sensible`, `christoomey/vim-tmux-navigator`. Install TPM
  with `scripts/arch/tmux.sh`, then press `<prefix>I` inside tmux.
- `<prefix>c` runs `scripts/tmux/dev-new-window.sh`: pick a layout
  (`choose-layout.sh`: single, triple, side, stacked, opencode) then a project
  (`choose-project.sh` via fzf). Dismissing a prompt keeps the session's local
  default; STRUDEL and OPENCODE sessions have dedicated 3-pane layouts.
- `scripts/tmux/zmux-init.sh` builds `rc`, `dev`, `strudel`, and `opencode`
  workspaces (including `ztimer` and OpenCode panes); `battery.sh` and `net.sh`
  feed status segments; `scripts/zsh/tmux-job-done.zsh` marks finished long
  jobs green/red on the window tab.

## Terminals and Linux desktop

- **Ghostty (`ghostty/config`):** preferred terminal (`TERMINAL=ghostty`),
  hand-maintained ANSI 16 palette checked by the color test suite.
- **Rex (`rex/init.lua`, `rex/zedro-dracula.conf`):** macOS terminal and
  multiplexer. `init.lua` defines the `zedro_dracula_theme` action, which
  re-imports the generated Ghostty-format palette and selects it in Rex
  (`rex -C <client> do zedro_dracula_theme`, or run "Apply Zedro Dracula Theme"
  from Rex's command palette; CLI-triggered client actions require Remote
  Control to be enabled in Rex's settings).
- **Kitty (`kitty/kitty.conf`):** hand-maintained config that includes the
  generated `dracula.conf`; `diff.conf` is also generated.
- **Hyprland (`hypr/`):** `hyprland.conf`, `config/keybinds.conf`,
  `hypridle.conf`, `hyprlock.conf`, `hyprpaper.conf`, generated
  `colors/dracula.conf`, and `scripts/hyprinit.sh`. Uses `fuzzel` as `$menu`.
- **Omarchy theme (`omarchy/zedro-dracula/`):** generated `colors.toml` plus
  backgrounds; activate with `omarchy theme set zedro-dracula`.
- **Waybar (`waybar/`)** and **Eww (`eww/`):** configs plus generated CSS
  (`waybar/style.css`, `eww/eww.scss`); Eww includes `scripts/run.sh` and
  `scripts/wifi.sh`.
- **Fuzzel (`fuzzel.ini`, `fuzzel/fuzzel.ini`)** and **GTK
  (`gtk/gtk-{3,4}.0/gtk.css`):** generated from the palette; apply manually.
- **Other desktop assets:** `wallpapers/`, `electron-flags.conf` (Wayland Ozone
  flags), `kbd-rice/` (CIDOO ABM066 keyboard layout JSONs), and `eww_ref/` /
  `hypr_ref/` reference snapshots kept for comparison.

## OpenCode agents and vault tooling

`opencode/` holds the global OpenCode V2 configuration — `AGENTS.md`,
`opencode.json` (model tiers, provider policy, permissions), 17 slash commands,
18 agent definitions, and 9 skills. See [`opencode/README.md`](opencode/README.md)
for the full architecture, model tier table, command list, and security split.

Highlights:

- **Public vs private split:** public config in `opencode/`; personal memory,
  personality, docs, and shared skills live in the standalone private repo
  `PedroZappa/agent-memory` under `~/.local/share/opencode/agent-memory`.
  `make check-secrets`, `make check-memory`, `make check-memory-layout`, and the
  installed Git hooks enforce credential hygiene and keep private memory out of
  this repository.
- **Memory sync:** `make memory-sync` rebases, audits, commits, and pushes the
  private repo; a systemd user timer (Linux, 15 min) or LaunchAgent (macOS,
  30 min) keeps it running.
- **Usage & vault helpers:** `project-usage` (linked to `~/.local/bin`),
  `scripts/opencode/vault-health.mjs` (read-only link/frontmatter/duplicate
  health report), and `opencode/scripts/audio-inspect.py` (local ffmpeg/numpy
  audio analysis and spectrogram output for the `composer` and `audio-engineer`
  agents).
- **Opt-in interactive wizard:** `make wizard` runs
  `scripts/opencode/vault-wizard.mjs`, an Obsidian vault workflow check
  documented in [`docs/VAULT_WIZARD_MANUAL.md`](docs/VAULT_WIZARD_MANUAL.md).
  It is never part of `make check` or CI.
- [`docs/SYNCTHING_VAULT_PLAN.md`](docs/SYNCTHING_VAULT_PLAN.md) documents how
  the vault and per-machine usage snapshots converge across hosts.

## Utility configs

Linked by `make install`:

| Config | Path | Purpose |
| --- | --- | --- |
| atuin | `atuin/config.toml` | Shell history sync |
| bat | `bat/config` | `PAGER` / syntax-highlighted file viewer |
| btop | `btop/btop.conf`, generated theme | System monitor |
| fzf | `fzf/fzf.conf` | Generated fuzzy-finder palette |
| ghostty, kitty | `ghostty/config`, `kitty/` | Terminal emulators |
| nushell | `nushell/config.nu`, `env.nu` | Nushell environment |
| spotify-player | `spotify-player/app.toml` | Spotify TUI |
| starship | `starship.toml` | Shell prompt |
| Linux desktop | `eww/`, `hypr/`, `waybar/`, `omarchy/zedro-dracula/` | Desktop shell and theme |

Manual-only configs (not linked by `make install`; symlink the ones you use):

```sh
mkdir -p ~/.config/{i3,mc,weechat,gtk/3.0,gtk/4.0,Code/User,posting} \
         ~/.local/share/mc/skins
ln -sfn ~/.dotfiles/i3/config ~/.config/i3/config
ln -sfn ~/.dotfiles/mc/ini ~/.config/mc/ini
ln -sfn ~/.dotfiles/mc/panels.ini ~/.config/mc/panels.ini
ln -sfn ~/.dotfiles/mc/skins/dracula.ini ~/.local/share/mc/skins/dracula.ini
ln -sfn ~/.dotfiles/mc/skins/dracula256.ini ~/.local/share/mc/skins/dracula256.ini
for f in ~/.dotfiles/weechat/*.conf; do ln -sfn "$f" ~/.config/weechat/"$(basename "$f")"; done
ln -sfn ~/.dotfiles/fuzzel.ini ~/.config/fuzzel.ini
ln -sfn ~/.dotfiles/yazi ~/.config/yazi
ln -sfn ~/.dotfiles/zed ~/.config/zed
ln -sfn ~/.dotfiles/gtk/gtk-3.0/gtk.css ~/.config/gtk-3.0/gtk.css
ln -sfn ~/.dotfiles/gtk/gtk-4.0/gtk.css ~/.config/gtk-4.0/gtk.css
ln -sfn ~/.dotfiles/code/settings.json ~/.config/Code/User/settings.json
ln -sfn ~/.dotfiles/posting/config.yaml ~/.config/posting/config.yaml
ln -sfn ~/.dotfiles/.lnav ~/.config/.lnav
```

`completion_zsh/_arduino-cli` is read directly from `fpath` — no symlink
needed. `gnome-shell-extension.ini` is a GNOME dconf dump, not a config link:

```sh
dconf load /org/gnome/shell/extensions/ < ~/.dotfiles/gnome-shell-extension.ini
dconf dump /org/gnome/shell/extensions/ > ~/.dotfiles/gnome-shell-extension.ini
```

## Interactive menus and scripts

- `make zd-ui` (or the `zd-ui` shell alias) runs
  `scripts/zd-ui/zd-ui.py`: preview and switch Nerd Font status-bar icons,
  separators, and tmux presentation for yazi, Neovim lualine, and tmux
  window tabs, pane titles, icons, alerts, and status layout. Catalogs live in
  `scripts/zd-ui/{pairs,glyphs,choices}.json` (Nerd Font 3.5.1 names).
  Every glyph option also offers a `none` choice that removes the glyph while
  keeping its spacing (e.g. the tmux window separator).
  The interactive picker supports multiple programs and options per run; press
  `Ctrl-B` to step back one menu (value → options → programs), `Ctrl-G` to jump
  straight to the program menu, `Ctrl-R` in the option menu to re-pick staged
  values, `Ctrl-X` in the option menu to clear a program's staged options, and
  `Esc` to cancel the whole run atomically. Revisiting an option menu adds to
  staged options instead of replacing them, unchanged menus and staged values
  are skipped, and a final `review>` menu previews the combined diff with
  `apply / more / cancel`; previews reflect in-run staged choices. Run
  `--controls` for the full key and CLI reference. See
  [docs/ZD_UI_ROADMAP.md](docs/ZD_UI_ROADMAP.md) for planned improvements.
  Supports `--controls`, `--list`, `--current`, `--check`, `--preview-*`,
  repeatable `--diff OPTION=CHOICE` / `--set OPTION=CHOICE` (legacy
  `OPTION CHOICE` also works), `--plan FILE|-` (JSON object or list),
  `--option OPTION`, `--no-apply`, and `--no-reload`.
- `make wizard` runs the opt-in vault workflow wizard (see above).

| Area | Scripts |
| --- | --- |
| Build & docs | `compile.sh`, `autocompile.sh` (entr loop), `gendate.sh`, `timer.sh`, `devenv.sh`, `scripts/starship/{valgrind-pid.sh,minitalk-pid.sh}` |
| Arch bootstrap | `scripts/arch/{build,sym,zap,tmux,yay,gdm,chsh}.sh` |
| tmux | `scripts/tmux/{choose-layout,choose-project,dev-new-window,zmux-init,zmux-kill,battery,net,opencode-alert}.sh` |
| zsh helpers | `scripts/zsh/{zsh-greet,cowsay-fortune,boxes,toolsman,gh-runs}.sh`, `gh-runs.awk`, `project-usage.zsh`, `tmux-job-done.zsh` |
| OpenCode | `scripts/opencode/{project-usage.mjs,vault-health.mjs,vault-wizard.mjs,memory-sync.sh,memory-audit.sh,memory-layout.sh,security-check.sh,secret-rules.sh}` plus hooks and systemd/launchd units |
| Media & misc | `scripts/audio/{send-stream,read-stream}.sh`, `ffmpeg/mp4-gif.sh`, `screencast.sh`, `i3/kill-screenrec.sh`, `strudel/strudel-updates.sh`, `scripts/env/{obsidian,ztimer}.sh`, `zedro.sh`, generated `scripts/colors.sh` |
| Submodule apps | `scripts/zemoji` (emoji picker, `zemoji`), `scripts/env/zEnv_projects` (repo cloner, `update_env`) |

## Known legacy and inert files

- `.bashrc`, `.bash_aliases`, and `.vimrc` contain no active configuration.
- `scripts/kitty.sh` has unresolved merge-conflict markers; do not run it.
- `scripts/nixos/nixos-rebuild.sh` and the `nixr`/`nixdbg` aliases reference
  `~/.dotfiles/nixos`, which is absent from this checkout.
- `.zprofile`, `.env`, `.xsessionrc`, `zedro.txt`, `gist/arch-install.md`,
  `eww_ref/`, `hypr_ref/`, and `kbd-rice/` are local notes or reference assets,
  not bootstrap targets.
