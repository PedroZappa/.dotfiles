#!/usr/bin/env bash
# Idempotent dotfiles bootstrap: symlink configs and write OS-local git config.
set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DRY_RUN=0

case "${1:-}" in
  --dry-run|-n) DRY_RUN=1 ;;
  "" ) ;;
  *) echo "usage: $(basename "$0") [--dry-run]" >&2; exit 2 ;;
esac

run() {
  if (( DRY_RUN )); then
    printf '+ %s\n' "$*"
  else
    "$@"
  fi
}

link() {
  local src="$1" dst="$2"
  if [[ -d "$dst" && ! -L "$dst" ]]; then
    printf 'skip (real directory): %s\n' "$dst" >&2
    return 0
  fi
  run mkdir -p "$(dirname "$dst")"
  run ln -sfn "$src" "$dst"
}

# Home dotfiles
for name in .clang-format .editorconfig .gdbinit .gitconfig .mcphost.json \
            .tmux.conf .vimrc .zshenv .zshrc; do
  link "$DOTFILES/$name" "$HOME/$name"
done

# XDG configs
for name in atuin bat btop ghostty kitty nushell nvim spotify-player starship.toml; do
  link "$DOTFILES/$name" "${XDG_CONFIG_HOME:-$HOME/.config}/$name"
done

# Linux desktop configs
if [[ $(uname -s) == Linux ]]; then
  for name in eww hypr waybar; do
    link "$DOTFILES/$name" "${XDG_CONFIG_HOME:-$HOME/.config}/$name"
  done
fi

# OpenCode
OC="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"
for name in AGENTS.md opencode.json agents commands skills; do
  link "$DOTFILES/opencode/$name" "$OC/$name"
done

# zsh cache for completion dump and history
run mkdir -p "${XDG_CACHE_HOME:-$HOME/.cache}/zsh"

# OS-specific git credential helper (tracked .gitconfig includes this file).
if [[ ! -e "$HOME/.gitconfig.local" ]]; then
  helper=cache
  [[ $(uname -s) == Darwin ]] && helper=osxkeychain
  if (( DRY_RUN )); then
    printf '+ write %s ([credential] helper = %s)\n' "$HOME/.gitconfig.local" "$helper"
  else
    printf '[credential]\n\thelper = %s\n' "$helper" > "$HOME/.gitconfig.local"
    chmod 600 "$HOME/.gitconfig.local"
  fi
fi

# Git pre-commit hook: enforce OpenCode secret hygiene on public commits.
HOOK_PATH="$(git -C "$DOTFILES" rev-parse --absolute-git-dir)/hooks/pre-commit"
run ln -sfn "$DOTFILES/scripts/opencode/pre-commit" "$HOOK_PATH"

printf 'dotfiles: setup complete\n'
