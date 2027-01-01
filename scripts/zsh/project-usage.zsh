# Convenience layer for the per-project OpenCode usage status CLI.
# Provides `pu` and throttles automatic refreshes after OpenCode invocations.

_project-usage-cli() {
  if [[ -x "$HOME/.local/bin/project-usage" ]]; then
    command "$HOME/.local/bin/project-usage" "$@"
  elif [[ -n "${DOTFILES:-}" && -f "$DOTFILES/scripts/opencode/project-usage.mjs" ]]; then
    command node "$DOTFILES/scripts/opencode/project-usage.mjs" "$@"
  else
    return 127
  fi
}

_project-usage-mark() {
  local marker="${XDG_CACHE_HOME:-$HOME/.cache}/project-usage/last-sync"
  mkdir -p "${marker:h}" 2>/dev/null || true
  printf '%s\n' "${EPOCHSECONDS:-$(date +%s)}" > "$marker" 2>/dev/null || true
}

if (( $+commands[project-usage] )); then
  # Refresh at most once per PU_SYNC_INTERVAL seconds (default 60) after an
  # OpenCode command exits; `pu sync` always forces a fresh sync.
  opencode() {
    command opencode "$@"
    local rc=$?
    local interval=${PU_SYNC_INTERVAL:-60}
    local marker="${XDG_CACHE_HOME:-$HOME/.cache}/project-usage/last-sync"
    local now=${EPOCHSECONDS:-$(date +%s)}
    local last=0
    [[ -f "$marker" ]] && read -r last < "$marker" 2>/dev/null || true
    if (( now - last >= interval )); then
      _project-usage-mark
      _project-usage-cli sync --quiet 2>/dev/null || true
    fi
    return "$rc"
  }

  # pu            -> show current project's status (syncing first if needed)
  # pu sync       -> force refresh of all projects + vault log
  # pu pick       -> fzf-select a project and show its status
  # pu --json     -> show current project as JSON
  pu() {
    local mode=show
    case "${1:-}" in
      sync|show|pick|help|-h|--help) mode="$1"; shift ;;
    esac
    case "$mode" in
      sync)
        _project-usage-mark
        _project-usage-cli sync "$@"
        ;;
      show)
        if ! _project-usage-cli show "$@" 2>/dev/null; then
          _project-usage-mark
          _project-usage-cli sync --quiet
          _project-usage-cli show "$@"
        fi
        ;;
      pick)
        (( $+commands[fzf] )) || { echo 'pu: fzf is required' >&2; return 1; }
        local roots=()
        [[ -d "${PU_ROOT:-}" ]] && roots+=("$PU_ROOT")
        [[ -d "$HOME/C0D3" ]] && roots+=("$HOME/C0D3")
        [[ -d "$DOTFILES" ]] && roots+=("$DOTFILES")
        [[ -d "${OBSIDIAN_VAULT_PATH:-}" ]] && roots+=("$OBSIDIAN_VAULT_PATH")
        (( ${#roots} )) || { echo 'pu: no project roots configured' >&2; return 1; }
        local chosen
        chosen="$(find -- "${roots[@]}" -name .opencode-usage.md -print0 2>/dev/null \
          | sed -z 's|/.opencode-usage.md$||' \
          | fzf --read0 --prompt='Project usage > ')" || return 0
        [[ -n "$chosen" ]] && _project-usage-cli show "$chosen" "$@"
        ;;
      help|-h|--help) _project-usage-cli --help ;;
    esac
  }
fi

# Ctrl-X u: fuzzy-pick a project and print its usage status.
if (( $+commands[fzf] )) && [[ -t 0 ]]; then
  pu-picker-widget() {
    pu pick
    local ret=$?
    zle reset-prompt
    return "$ret"
  }
  zle -N pu-picker-widget
  bindkey '^Xu' pu-picker-widget
fi
