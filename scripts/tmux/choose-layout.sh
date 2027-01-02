#!/usr/bin/env bash
# Fuzzy-select a new-window layout template.
# Prints the chosen layout ID to stdout; exits non-zero when dismissed.
# No tmux dependency, so any session or script can reuse it.
set -euo pipefail

PROMPT="Layout > "
POPUP_MODE=false

show_help() {
    cat << EOF
Usage: $(basename "$0") [OPTIONS]

Fuzzy-select a window layout template. Prints the layout ID to stdout.
Exits non-zero when dismissed with Esc.

OPTIONS:
    --prompt TEXT    fzf prompt (default: "$PROMPT")
    --popup          Fill the enclosing tmux popup (no inner fzf border)
    -h, --help       Show this help
EOF
}

while [[ $# -gt 0 ]]; do
    case $1 in
        --prompt)
            [[ -n ${2:-} ]] || { echo "Error: --prompt requires a value" >&2; exit 1; }
            PROMPT="$2"
            shift 2
            ;;
        --popup)
            POPUP_MODE=true
            shift
            ;;
        -h|--help)
            show_help
            exit 0
            ;;
        *)
            echo "Unknown option: $1" >&2
            exit 1
            ;;
    esac
done

command -v fzf >/dev/null 2>&1 || { echo "choose-layout: fzf is required" >&2; exit 1; }
# fzf reads /dev/tty even when its stdin is our candidate pipe, so check that
# a controlling terminal exists instead of testing stdin/stdout descriptors.
if ! (exec 3</dev/tty) 2>/dev/null; then
    echo "choose-layout: interactive terminal required" >&2
    exit 1
fi

# Use the generated Zedro Dracula fzf palette (colors/zedro-dracula.toml).
# tmux servers can predate .zshenv, so fall back to the dotfiles path.
if [[ ! -r ${FZF_DEFAULT_OPTS_FILE:-} ]]; then
    export FZF_DEFAULT_OPTS_FILE="${DOTFILES:-$HOME/.dotfiles}/fzf/fzf.conf"
fi

# Keep IDs in sync with apply_layout in dev-new-window.sh.
layouts=(
    $'single\tSingle pane (local default)'
    $'triple\t3 panes: main + 2 bottom (shells)'
    $'side\t2 panes: side by side'
    $'stacked\t2 panes: stacked'
    $'opencode\t3 panes: opencode + cava + shell'
)

fzf_args=(
    --delimiter=$'\t' --with-nth=2 --nth=2
    --prompt="$PROMPT" --exit-0 --select-1
)
# Inside a tmux popup, let fzf fill it; an inner fzf border would look like a
# second window nested inside the Dracula-styled popup frame.
if [[ $POPUP_MODE == false ]]; then
    fzf_args+=(--height=40% --layout=reverse --border)
fi

selected="$(
    printf '%s\n' "${layouts[@]}" | fzf "${fzf_args[@]}" | cut -f1
)" || exit 130

[[ -n $selected ]] || exit 130
printf '%s\n' "$selected"
