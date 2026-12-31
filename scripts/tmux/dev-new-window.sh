#!/usr/bin/env bash
# Bound to <prefix>c: in STRUDEL always open a new window in the STRUDEL/
# folder; elsewhere fuzzy-pick a C0D3 git repo, falling back to the CWD of the
# pane where <prefix>c was pressed when the picker is dismissed. In DEV, a
# chosen project is mirrored in OPENCODE with its 3-pane layout.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHOOSE_PROJECT="$SCRIPT_DIR/choose-project.sh"
ROOT="${REPOS:-$HOME/C0D3/}"
ROOT="${ROOT%/}"
STRUDEL_ROOT="$ROOT/STRUDEL"
FALLBACK_DIR="${1:-$(tmux display-message -p '#{pane_current_path}')}"
SESSION="$(tmux display-message -p '#{session_name}')"

if [[ $SESSION == STRUDEL ]]; then
    # '=STRUDEL:' forces an exact session match with the next free window index;
    # a window auto-named STRUDEL would otherwise shadow the session target.
    tmux new-window -t '=STRUDEL:' -c "$STRUDEL_ROOT"
    exit 0
fi

open_fallback() {
    # Keep OPENCODE's after-new-window splits in the fallback window's cwd.
    if [[ $SESSION == OPENCODE ]]; then
        tmux set-option -t OPENCODE @project "$FALLBACK_DIR"
    fi
    tmux new-window -t "=$SESSION:" -c "$FALLBACK_DIR"
}

TMP="$(mktemp "${TMPDIR:-/tmp}/opencode/dev-new-window.XXXXXX")"
trap 'rm -f "$TMP"' EXIT

printf -v qroot '%q' "$ROOT"
printf -v qtmp '%q' "$TMP"
printf -v qprompt '%q' "$SESSION project > "
tmux display-popup -E -w 60% -h 40% -T "$SESSION project" \
    -s 'fg=#f8f8f2,bg=#282a36' \
    -S 'fg=#bd93f9,bg=#282a36' \
    "$CHOOSE_PROJECT --popup --root $qroot --maxdepth 2 --prompt $qprompt > $qtmp" \
    || { open_fallback; exit 0; }

[[ -s $TMP ]] || { open_fallback; exit 0; }
project="$(tail -n 1 "$TMP")"
[[ -d $project ]] || { open_fallback; exit 0; }

name="$(basename "$project")"
# OPENCODE's after-new-window hook splits panes using @project, so update it
# before creating any window there (including the DEV mirror).
if [[ $SESSION == OPENCODE ]] || [[ $SESSION == DEV && -n "$(tmux has-session -t OPENCODE 2>/dev/null && printf yes)" ]]; then
    tmux set-option -t OPENCODE @project "$project"
fi
tmux new-window -t "=$SESSION:" -n "$name" -c "$project"
if [[ $SESSION == DEV ]] && tmux has-session -t OPENCODE 2>/dev/null; then
    tmux new-window -t '=OPENCODE:' -n "$name" -c "$project"
fi
