#################
### Setup Env ###
#################

# Set language
export LANG=en_US.UTF-8

# set Architeture
export ARCH=$(uname -m)
# System hostname (macOS + Linux)
export HOSTNAME="$(hostname)"

# Set compiler
export CC=clang
export CXX=clang++

# XDG Base Directory Specification
export XDG_CONFIG_HOME="$HOME/.config"
export XDG_DATA_HOME="$HOME/.local/share"
export XDG_CACHE_HOME="$HOME/.cache"

# Github Repos 
export REPOS="$HOME/C0D3/"
export GIT_USER="PedroZappa"

# Dotfiles & Scripts
export DOTFILES="$HOME/.dotfiles"
export SCRIPTS="$DOTFILES/scripts"

# bun
export BUN_INSTALL="$HOME/.bun"
export PATH="$BUN_INSTALL/bin:$PATH"

# Add NixOS bin/ to PATH
# export PATH="$PATH:/run/current-system/sw/bin"
# Add ~/.local/bin to PATH
export PATH="$HOME/.local/bin:$PATH"
# Add 42's ~/homebrew/bin to PATH
# export PATH="$HOME/sgoinfre/homebrew/bin:$PATH"
# Add ~/.dotfiles/scripts to PATH
export PATH="$SCRIPTS:$PATH"
# Add homebrew to PATH
if [[ $USER == "passunca" ]]; then
	export PATH="$HOME/sgoinfre/homebrew/bin:$PATH"
	export PATH="$HOME/sgoinfre/passunca/homebrew/bin:$PATH"
	export PATH="$HOME/sgoinfre/passunca/homebrew/sbin:$PATH"
	export PATH="$HOME/sgoinfre/rust/build/x86_64-unknown-linux-gnu/stage0/bin:$PATH"
elif [[ $USER == "zedr0" && -x /home/linuxbrew/.linuxbrew/bin/brew ]]; then
	eval "$(/home/linuxbrew/.linuxbrew/bin/brew shellenv)"
elif [[ $USER == "zedro" ]]; then
	for dir in \
		/home/linuxbrew/.linuxbrew/bin \
		/home/linuxbrew/.linuxbrew/sbin \
		/usr/local/Cellar/neovim/0.10.3/bin \
		/usr/local/include/JUCE-8.0.6/modules
	do
		[[ -d "$dir" ]] && export PATH="$dir:$PATH"
	done
	unset dir
fi
export PATH="$PATH:$HOME/go/bin"

# colored GCC warnings and errors
export GCC_COLORS='error=01;31:warning=01;35:note=01;36:caret=01;32:locus=01:quote=01'

# Ollama: restrict cross-origin access to loopback only
export OLLAMA_ORIGINS="http://localhost,http://127.0.0.1"

# Disables interactive terminal banners by default; set DOTFILES_BANNERS=1 to opt in.
export DOTFILES_BANNERS="${DOTFILES_BANNERS:-0}"

# Obsidian
case "$(uname -s)" in
    Linux)
        export OBSIDIAN_ZEDRO=""
        ;;
    Darwin)
        export OBSIDIAN_ZEDRO=""
        ;;
esac

# Project/vault paths are exported here so every zsh session (and any process
# it launches) can read them. Scripts that run outside zsh source the same files.
source "$DOTFILES/scripts/env/obsidian.sh"
source "$DOTFILES/scripts/env/ztimer.sh"


##############
### Tools ###
##############

# Preferred applications
export EDITOR="nvim"
export PAGER="bat"
export TERMINAL="ghostty"
export BROWSER="chromium"

# fzf palette from colors/zedro-dracula.toml (generated into ~/.config/fzf/fzf.conf)
export FZF_DEFAULT_OPTS_FILE="$XDG_CONFIG_HOME/fzf/fzf.conf"

###########
### Nix ###
###########

# export NIX_BUILD_SHELL=$(which zsh)


###################
### zsh History ###
###################

[[ -d "$XDG_CACHE_HOME/zsh" ]] || mkdir -p "$XDG_CACHE_HOME/zsh"
export HISTFILE="$XDG_CACHE_HOME/zsh/history"
export HISTSIZE=10000
export SAVEHIST=10000

###################
### Clean up ~/ ###
###################

#export XAUTHORITY="$XDG_RUNTIME_DIR/Xauthority"

# nvm is loaded lazily from .zshrc so non-interactive zsh processes stay fast.
export NVM_DIR="$HOME/.nvm"

#####################
# OpenCode Config ###
#####################

# export OPENCODE_MODEL_PROVIDER="ollama"
# export OPENCODE_BASE_URL="http://localhost:11434/v1"
# export OPENCODE_MODEL_NAME="deepseek-coder-v2"

# Deduplicate PATH: repeated entries make command lookups (e.g. Neovim's
# vim.fn.executable) noticeably slower. Keeps first occurrence order.
typeset -U path
export PATH

