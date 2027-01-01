# zedro-dotfiles

Installation instructions to my favourite digital tools.

___

## Table o'Contents

<p>
    ~
    <a href="#cloning-zedro-dotfiles">Cloning</a> ~
    <a href="#setup-zsh">Setup zsh</a> ~
    <a href="#setup-vim">Setup vim</a> ~
    <a href="#setup-tmux">Setup tmux</a> ~
    <a href="#setup-terminal">Setup Terminal</a> ~
    <a href="#other-utilities">Other Utilities</a> ~
</p>

___

### Cloning `zedro-dotfiles`

```sh
git clone git@github.com:PedroZappa/.dotfiles.git ~/.dotfiles
git submodule update --init --recursive --progress

# to update submodules
git submodule update --remote --merge
``` 

#### Bootstrap symlinks and OS-local config

```sh
make install ARGS=--dry-run   # preview
make install                  # idempotent ln -sfn + ~/.gitconfig.local + zsh cache
```

`scripts/setup.sh` links the shell, editor, terminal, and OpenCode configs and
writes `~/.gitconfig.local` with the OS-appropriate credential helper
(`osxkeychain` on macOS, `cache` on Linux). `~/.zprofile` is intentionally
machine-local (Homebrew/Rust setup).

#### Run regression checks

```sh
make check   # runs scripts/*/*.test.sh, color drift checks, OpenCode secret/memory audits, and git diff --check
```

#### Global color scheme (Zedro Dracula)

`colors/zedro-dracula.toml` is the single source of truth for every color in
this repo. It captures the Dracula base palette, the black-surface/neon UI
accents from Neovim, and the 16 ANSI terminal colors. Templates live in
`colors/templates/`; `scripts/colors/generate.py` renders them into:

- `scripts/colors.sh` (exported `ZD_*` tokens + truecolor legacy ANSI variables)
- `.tmux.conf` (generated `zd_*` palette variable block used throughout the file)
- `nvim/lua/zedro/palette.lua` (consumed by `dracula.lua` and other UI plugins)
- `scripts/opencode/wizard-colors.mjs` (ANSI helper output)
- `kitty/dracula.conf`, `kitty/diff.conf`, `hypr/colors/dracula.conf`
- `ghostty/config`, `btop/themes/zedro-dracula.theme`, `zed/themes/dracula.json`
- `waybar/style.css`, `eww/eww.scss`, `gtk/gtk-{3,4}.0/gtk.css`, `fuzzel.ini`, `fuzzel/fuzzel.ini`
- `fzf/fzf.conf` (symlinked to `~/.config/fzf/fzf.conf`; `.zshenv` exports `FZF_DEFAULT_OPTS_FILE` so every fzf menu uses the palette)
- `omarchy/zedro-dracula/colors.toml` (symlinked to `~/.config/omarchy/themes/zedro-dracula`; apply with `omarchy theme set zedro-dracula` so the whole desktop follows the palette)

```sh
make colors        # regenerate after editing colors/zedro-dracula.toml
make check-colors  # fail on drift or off-palette hex literals
```

Hand-synced configs (`starship.toml`, `kitty/kitty.conf`, `scripts/tmux/choose-project.sh`)
and named-color consumers (`nushell`, `weechat`, `mc`, `bat`, `spotify-player`)
inherit their palette from the generated ANSI 16 map. `make check` runs
`scripts/colors/colors.test.sh`, which fails on any off-palette hex literal in
active configs.

___

## Setup i3
```sh
ln -s ~/.dotfiles/i3/config ~/.config/i3/config
```

___

## Setup [bash](https://www.gnu.org/software/bash/)

```sh
ln -s ~/.dotfiles/.bashrc ~/.bashrc
ln -s ~/.dotfiles/.bash_aliases ~/.bash_aliases
```
___

## Setup [zsh](https://www.zsh.org/)

```sh
ln -s ~/.dotfiles/.zshenv ~/.zshenv
ln -s ~/.dotfiles/.zshrc ~/.zshrc
```

- `.zshenv` stays minimal (env vars only); `nvm` loads lazily on first `nvm` call.
- Completion dump lives at `$XDG_CACHE_HOME/zsh/.zshcompdump-$ZSH_VERSION`; delete it to rebuild.
- `fastfetch`/greet/cowsay banners show only in real interactive terminals; set `DOTFILES_BANNERS=0` to disable.
- Secrets are not sourced globally. `OBSIDIAN_API_KEY` lives in the macOS Keychain
  (`security add-generic-password -a "$USER" -s obsidian-api-key -w`); run
  `load-obsidian-key` before tools that need it (e.g. `load-obsidian-key && mcphost`).

#### Setup [zap](https://github.com/zap-zsh/zap) plugin manager

```sh
zsh <(curl -s https://raw.githubusercontent.com/zap-zsh/zap/master/install.zsh) --branch release-v1
```

#### Install [`starship`](https://starship.rs/) prompt

```sh
curl -sS https://starship.rs/install.sh | sh
ln -s ~/.dotfiles/starship.toml ~/.config/starship.toml
```

___

# Setup [vim](https://www.vim.org/)


#### Setup [vim](https://www.vim.org/)

```sh
ln -s ~/.dotfiles/.vimrc ~/.vimrc
```

#### Install [vim-plug](https://github.com/junegunn/vim-plug)

```sh
# Install vim-plug
curl -fLo ~/.vim/autoload/plug.vim --create-dirs \
https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim

mkdir -p ~/.vim ~/.vim/autoload ~/.vim/backup ~/.vim/colors ~/.vim/plugged

# Install desired color scheme
cd ~/.vim/colors
curl -o molokai.vim https://raw.githubusercontent.com/tomasr/molokai/master/colors/molokai.vim
curl -o dracula.vim https://raw.githubusercontent.com/dracula/vim/210e0961b9bd765b5b46a84d0631271ee8e6af64/colors/dracula.vim
```

#### Setup [neovim](https://neovim.io/doc/)

```sh
ln -s ~/.dotfiles/nvim/ ~/.config/
```

___

## Setup [tmux](https://github.com/tmux/tmux) 

```sh
ln -s ~/.dotfiles/.tmux.conf ~/.tmux.conf
```

Omarchy's defaults (`~/.config/tmux/omarchy.conf`) are loaded only when present.

#### Install [`oh-my-tmux`](https://github.com/gpakosz/.tmux)

```sh
cd
git clone https://github.com/gpakosz/.tmux.git
ln -s -f .tmux/.tmux.conf
```

___

## Setup [kitty](https://sw.kovidgoyal.net/kitty/)

```sh
curl -L https://sw.kovidgoyal.net/kitty/installer.sh | sh /dev/stdin
ln -s ~/.dotfiles/kitty/kitty.conf ~/.config/kitty/kitty.conf

# Add kitty to path
sudo ln -s ~/.local/kitty.app/bin/kitty /usr/local/bin/

# kitty dracula theme (generated from colors/zedro-dracula.toml)
ln -s ~/.dotfiles/kitty/dracula.conf ~/.config/kitty/dracula.conf
ln -s ~/.dotfiles/kitty/diff.conf ~/.config/kitty/diff.conf

```

___

## Other Utilities

#### Setup [btop](https://github.com/aristocratos/btop)

```sh
ln -s ~/.dotfiles/btop/btop.conf ~/.config/btop/btop.conf
```

#### Setup [Midnight Commander](https://midnight-commander.org/)

```sh
# mc config
ln -s ~/.dotfiles/mc/ini ~/.config/mc/ini
ln -s ~/.dotfiles/mc/panels.ini ~/.config/mc/panels.ini

# Dracula Color Scheme
# dracula
ln -s ~/.dotfiles/mc/skins/dracula.ini ~/.local/share/mc/skins/dracula.ini
# dracula256
ln -s ~/.dotfiles/mc/skins/dracula256.ini ~/.local/share/mc/skins/dracula256.ini
```

#### Install [neofetch](https://github.com/dylanaraps/neofetch)

```sh
sudo apt install neofetch
ln -s ~/.dotfiles/neofetch/config.conf ~/.config/neofetch/config.conf
```

#### Config [bat](https://github.com/sharkdp/bat)

```sh
ln -s ~/.dotfiles/bat/config ~/.config/bat/config
```

#### Config [WeeChat](https://github.com/weechat/weechat)

```sh
ln -s ~/.dotfiles/weechat/weechat.conf ~/.config/weechat/weechat.conf
ln -s ~/.dotfiles/weechat/plugins.conf ~/.config/weechat/plugins.conf
ln -s ~/.dotfiles/weechat/buflist.conf ~/.config/weechat/buflist.conf
ln -s ~/.dotfiles/weechat/spell.conf ~/.config/weechat/spell.conf
ln -s ~/.dotfiles/weechat/scripts.conf ~/.config/weechat/scripts.conf
```

#### Config [Spotify-tui](https://github.com/Rigellute/spotify-tui)

```sh
ln -s ~/.dotfiles/spotify-tui ~/.config/spotify-tui
```

___

## Gnome Shell Extensions

```sh
# Set gnome shell extensions
dconf load /org/gnome/shell/extensions/ < ~/.dotfiles/gnome-shell-extensions.ini

# Dump gnome shell extensions
dconf dump /org/gnome/shell/extensions/ > ~/.dotfiles/gnome-shell-extensions.ini
```
