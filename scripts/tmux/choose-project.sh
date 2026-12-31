#!/usr/bin/env bash
# Fuzzy-select a git repository project under a root directory.
# Prints the absolute path of the chosen project to stdout; no tmux dependency,
# so any session or script can reuse it.
set -euo pipefail

ROOT="${REPOS:-$HOME/C0D3/}"
MAXDEPTH=2
PROMPT="Project > "
HISTORY="${XDG_CACHE_HOME:-$HOME/.cache}/zmux/choose-project-history"
POPUP_MODE=false

show_help() {
    cat << EOF
Usage: $(basename "$0") [OPTIONS]

Fuzzy-select a git repo under ROOT (default: \$REPOS or ~/C0D3).
Prints the absolute path of the selected project to stdout.

OPTIONS:
    --root DIR       Root directory to search (default: $ROOT)
    --maxdepth N     Maximum directory depth (default: $MAXDEPTH)
    --prompt TEXT    fzf prompt (default: "$PROMPT")
    --popup          Fill the enclosing tmux popup (no inner fzf border)
    -h, --help       Show this help
EOF
}

while [[ $# -gt 0 ]]; do
    case $1 in
        --root)
            [[ -n ${2:-} ]] || { echo "Error: --root requires a value" >&2; exit 1; }
            ROOT="$2"
            shift 2
            ;;
        --maxdepth)
            [[ ${2:-} =~ ^[0-9]+$ ]] || { echo "Error: --maxdepth requires an integer" >&2; exit 1; }
            MAXDEPTH="$2"
            shift 2
            ;;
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

ROOT="${ROOT%/}"
[[ -d $ROOT ]] || { echo "choose-project: root not found: $ROOT" >&2; exit 1; }
command -v fzf >/dev/null 2>&1 || { echo "choose-project: fzf is required" >&2; exit 1; }
# fzf reads /dev/tty even when its stdin is our candidate pipe, so check that
# a controlling terminal exists instead of testing stdin/stdout descriptors.
if ! (exec 3</dev/tty) 2>/dev/null; then
    echo "choose-project: interactive terminal required" >&2
    exit 1
fi

mkdir -p "$(dirname "$HISTORY")"

# Scan for .git entries directly: -exec test would fork once per directory and
# add ~2.8s before the picker appears. -name matches both .git dirs and files
# (worktrees/submodules), and MAXDEPTH+1 maps to repo roots at depth MAXDEPTH.
candidates=()
while IFS= read -r git_path; do
    candidates+=("${git_path%/.git}")
done < <(find "$ROOT" -mindepth 1 -maxdepth "$((MAXDEPTH + 1))" -name .git -print | sort)
[[ ${#candidates[@]} -gt 0 ]] || { echo "choose-project: no git repos found under $ROOT" >&2; exit 1; }

# Dracula palette (matches ~/.dotfiles/hypr/colors/dracula.conf).
# fzf palette from colors/zedro-dracula.toml (Zedro Dracula)
DRACULA_COLORS='fg:#F8F8F2,bg:#282A36,hl:#BD93F9,fg+:#F8F8F2,bg+:#44475A,hl+:#50FA7B,info:#8BE9FD,prompt:#FF79C6,pointer:#50FA7B,marker:#FFB86C,spinner:#BD93F9,header:#6272A4,border:#6272A4,preview-bg:#21222C,preview-border:#44475A,gutter:-1'

fzf_args=(
    --delimiter=$'\t' --with-nth=1 --nth=1
    --color="$DRACULA_COLORS"
    --prompt="$PROMPT" --exit-0 --select-1
    --history="$HISTORY"
    --preview='git -C {2} status --short; git -C {2} log -1 --format="%h %ad %s" --date=short'
    --preview-window=right:40%:wrap
)
# Inside a tmux popup, let fzf fill it; an inner fzf border would look like a
# second window nested inside the Dracula-styled popup frame.
if [[ $POPUP_MODE == false ]]; then
    fzf_args+=(--height=40% --layout=reverse --border)
fi

selected=$(
    for dir in "${candidates[@]}"; do
        printf '%s\t%s\n' "${dir#"$ROOT"/}" "$dir"
    done | fzf "${fzf_args[@]}" | cut -f2
)

[[ -n $selected ]] || { echo "choose-project: no project selected" >&2; exit 1; }
printf '%s\n' "$selected"
