#!/usr/bin/env bash
# Bound to <prefix>c in the DEV session: pick a C0D3 git repo in a popup,
# open a DEV window there, and mirror it in OPENCODE with the 3-pane layout.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHOOSE_PROJECT="$SCRIPT_DIR/choose-project.sh"
ROOT="${REPOS:-$HOME/C0D3/}"

TMP="$(mktemp "${TMPDIR:-/tmp}/opencode/dev-new-window.XXXXXX")"
trap 'rm -f "$TMP"' EXIT

printf -v qroot '%q' "$ROOT"
printf -v qtmp '%q' "$TMP"
tmux display-popup -E -w 60% -h 40% -T 'DEV project' \
    -s 'fg=#f8f8f2,bg=#282a36' \
    -S 'fg=#bd93f9,bg=#282a36' \
    "$CHOOSE_PROJECT --popup --root $qroot --maxdepth 2 --prompt 'DEV project > ' > $qtmp" \
    || exit 0

[[ -s $TMP ]] || exit 0
project="$(tail -n 1 "$TMP")"
[[ -d $project ]] || exit 0

name="$(basename "$project")"
tmux new-window -t DEV -n "$name" -c "$project"
if tmux has-session -t OPENCODE 2>/dev/null; then
    tmux set-option -t OPENCODE @project "$project"
    tmux new-window -t OPENCODE -n "$name" -c "$project"
fi
