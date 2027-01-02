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
  if [[ ( "$src" == "$DOTFILES/opencode/opencode.json" || "$src" == "$DOTFILES/opencode/cli.json" ) && -f "$dst" && ! -L "$dst" ]]; then
    printf 'skip (local consumer config): %s\n' "$dst" >&2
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
for name in atuin bat btop fzf ghostty kitty nushell nvim spotify-player starship.toml; do
  link "$DOTFILES/$name" "${XDG_CONFIG_HOME:-$HOME/.config}/$name"
done

# Rex terminal config and generated palette
REX="${XDG_CONFIG_HOME:-$HOME/.config}/rex"
link "$DOTFILES/rex/init.lua" "$REX/init.lua"
link "$DOTFILES/rex/zedro-dracula.conf" "$REX/zedro-dracula.conf"

# On macOS, link Rex.app's bundled CLI ahead of Homebrew's unrelated Perl (R)?ex.
if [[ $(uname -s) == Darwin ]]; then
  REX_CLI="/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"
  [[ -x "$REX_CLI" ]] && link "$REX_CLI" "$HOME/.local/bin/rex"
fi

# Linux desktop configs
if [[ $(uname -s) == Linux ]]; then
  for name in eww hypr waybar; do
    link "$DOTFILES/$name" "${XDG_CONFIG_HOME:-$HOME/.config}/$name"
  done
  link "$DOTFILES/omarchy/zedro-dracula" "${XDG_CONFIG_HOME:-$HOME/.config}/omarchy/themes/zedro-dracula"
fi

# OpenCode
OC="${XDG_CONFIG_HOME:-$HOME/.config}/opencode"
for name in AGENTS.md opencode.json cli.json agents commands skills themes; do
  link "$DOTFILES/opencode/$name" "$OC/$name"
done
link "$DOTFILES/scripts/opencode/project-usage.mjs" "$HOME/.local/bin/project-usage"

# Standalone private agent-memory repository (not a submodule of .dotfiles).
MEM="${XDG_DATA_HOME:-$HOME/.local/share}/opencode/agent-memory"
if [[ ! -e "$MEM/.git" ]] && \
   git ls-remote --exit-code git@github.com:PedroZappa/agent-memory.git >/dev/null 2>&1; then
  run git clone -q git@github.com:PedroZappa/agent-memory.git "$MEM"
fi
if [[ -d "$MEM/files" ]]; then
  link "$MEM/files" "${XDG_DATA_HOME:-$HOME/.local/share}/opencode/files"
fi

# zsh cache for completion dump and history
run mkdir -p "${XDG_CACHE_HOME:-$HOME/.cache}/zsh"

# OS-specific git credential helper (tracked .gitconfig includes this file).
if [[ ! -e "$HOME/.gitconfig.local" && ! -L "$HOME/.gitconfig.local" ]]; then
  helper=cache
  [[ $(uname -s) == Darwin ]] && helper=osxkeychain
  if (( DRY_RUN )); then
    printf '+ write %s ([credential] helper = %s)\n' "$HOME/.gitconfig.local" "$helper"
  else
    (umask 077; printf '[credential]\n\thelper = %s\n' "$helper" > "$HOME/.gitconfig.local")
  fi
fi

# Git pre-commit hooks: enforce secret hygiene on public commits and in the
# standalone private memory repository.
HOOK_PATH="$(git -C "$DOTFILES" rev-parse --absolute-git-dir)/hooks/pre-commit"
run ln -sfn "$DOTFILES/scripts/opencode/pre-commit" "$HOOK_PATH"
PRE_PUSH_PATH="$(git -C "$DOTFILES" rev-parse --absolute-git-dir)/hooks/pre-push"
run ln -sfn "$DOTFILES/scripts/opencode/pre-push" "$PRE_PUSH_PATH"
if [[ -e "$MEM/.git" ]]; then
  MEM_HOOK_PATH="$(git -C "$MEM" rev-parse --absolute-git-dir)/hooks/pre-commit"
  if (( DRY_RUN )); then
    printf '+ render %s\n' "$MEM_HOOK_PATH"
  else
    root_esc="${DOTFILES//\\/\\\\}"
    root_esc="${root_esc//&/\\&}"
    root_esc="${root_esc//|/\\|}"
    hook_tmp="$(mktemp "${TMPDIR:-/tmp}/opencode-memhook.XXXXXX")"
    (umask 077; sed "s|__DOTFILES__|$root_esc|g" "$DOTFILES/scripts/opencode/memory-pre-commit" > "$hook_tmp")
    chmod 700 "$hook_tmp"
    mv -f "$hook_tmp" "$MEM_HOOK_PATH"
  fi
fi

# Periodic sync of the private agent-memory repository.
case "$(uname -s)" in
  Linux)
    if command -v systemctl >/dev/null; then
      UNIT_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
      run mkdir -p "$UNIT_DIR"
      run ln -sfn "$DOTFILES/scripts/opencode/systemd/opencode-memory-sync.service" "$UNIT_DIR/opencode-memory-sync.service"
      run ln -sfn "$DOTFILES/scripts/opencode/systemd/opencode-memory-sync.timer" "$UNIT_DIR/opencode-memory-sync.timer"
      if (( ! DRY_RUN )) && systemctl --user list-timers >/dev/null 2>&1; then
        systemctl --user daemon-reload
        systemctl --user enable --now opencode-memory-sync.timer >/dev/null
      fi
    fi
    ;;
  Darwin)
    AGENT_DIR="$HOME/Library/LaunchAgents"
    PLIST="$AGENT_DIR/com.pedrozappa.opencode-memory-sync.plist"
    run mkdir -p "$AGENT_DIR"
    if (( DRY_RUN )); then
      printf '+ render %s\n' "$PLIST"
    else
      home_esc="${HOME//\\/\\\\}"
      home_esc="${home_esc//&/\\&}"
      home_esc="${home_esc//|/\\|}"
      (umask 077; sed "s|__HOME__|$home_esc|g" "$DOTFILES/scripts/opencode/launchd/com.pedrozappa.opencode-memory-sync.plist" > "$PLIST")
      launchctl bootout "gui/$(id -u)" "$PLIST" 2>/dev/null || launchctl unload "$PLIST" 2>/dev/null || true
      launchctl bootstrap "gui/$(id -u)" "$PLIST" 2>/dev/null || launchctl load "$PLIST"
    fi
    ;;
esac

printf 'dotfiles: setup complete\n'
