#!/usr/bin/env bash
# Bound to <prefix>c: fuzzy-pick a window layout, then a project CWD, and open
# a new window with that layout. Both pickers dismiss with Esc:
#   - dismissed layout: session default (single pane locally, STRUDEL's 3-pane
#     shells in STRUDEL, OPENCODE's opencode + cava layout in OPENCODE)
#   - dismissed project: current pane's CWD (STRUDEL/ in STRUDEL)
# An explicit layout wins over the session's after-new-window layout hook.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHOOSE_PROJECT="$SCRIPT_DIR/choose-project.sh"
CHOOSE_LAYOUT="$SCRIPT_DIR/choose-layout.sh"
ROOT="${REPOS:-$HOME/C0D3/}"
ROOT="${ROOT%/}"
STRUDEL_ROOT="$ROOT/STRUDEL"
FALLBACK_DIR="${1:-$(tmux display-message -p '#{pane_current_path}')}"
SESSION="$(tmux display-message -p '#{session_name}')"

if [[ $SESSION == STRUDEL ]]; then
    FALLBACK_DIR="$STRUDEL_ROOT"
fi

# Build a Dracula-styled popup that writes the picker's output into $out.
# An empty $out (or non-zero popup status) means the picker was dismissed.
popup_pick() {
    local title=$1 prompt=$2 script=$3 out=$4 extra=${5:-}
    local qscript qprompt qout
    printf -v qscript '%q' "$script"
    printf -v qprompt '%q' "$prompt"
    printf -v qout '%q' "$out"
    tmux display-popup -E -w 60% -h 40% -T "$title" \
        -s 'fg=#f8f8f2,bg=#282a36' \
        -S 'fg=#bd93f9,bg=#282a36' \
        "$script --popup --prompt $qprompt $extra > $qout" || true
}

# Apply an explicit layout to a freshly created window. $win is a window ID.
apply_layout() {
    local win=$1 layout=$2 dir=$3
    case $layout in
        single)
            ;;
        triple)
            tmux split-window -v -l 2 -t "$win" -c "$dir"
            tmux split-window -h -t "$win.2" -c "$dir"
            tmux select-pane -t "$win.1"
            ;;
        side)
            tmux split-window -h -t "$win" -c "$dir"
            tmux select-pane -t "$win.1"
            ;;
        stacked)
            tmux split-window -v -t "$win" -c "$dir"
            tmux select-pane -t "$win.1"
            ;;
        opencode)
            tmux split-window -v -l 2 -t "$win" -c "$dir"
            tmux split-window -h -t "$win.2" -c "$dir"
            tmux send-keys -t "$win.2" "cava" C-m
            tmux send-keys -t "$win.1" "opencode -c" C-m
            tmux select-pane -t "$win.1"
            ;;
    esac
}

# Create a window and print its window ID. When an explicit layout was chosen,
# shadow the global after-new-window layout hook on this session for the
# duration of new-window so the hook cannot override the chosen layout.
create_window() {
    local session=$1 explicit=$2
    shift 2
    local win
    if [[ -n $explicit ]]; then
        tmux set-hook -t "=$session:" after-new-window 'run-shell true'
        if ! win="$(tmux new-window -P -F '#{window_id}' -t "=$session:" "$@")"; then
            tmux set-hook -u -t "=$session:" after-new-window
            return 1
        fi
        tmux set-hook -u -t "=$session:" after-new-window
    else
        win="$(tmux new-window -P -F '#{window_id}' -t "=$session:" "$@")"
    fi
    printf '%s\n' "$win"
}

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/opencode/dev-new-window.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT
LAYOUT_TMP="$TMP_DIR/layout"
PROJECT_TMP="$TMP_DIR/project"

# 1. Layout picker (before the CWD picker); dismissed -> empty layout.
popup_pick "$SESSION layout" "$SESSION layout > " "$CHOOSE_LAYOUT" "$LAYOUT_TMP"
layout="$(tail -n 1 "$LAYOUT_TMP" 2>/dev/null || true)"
case $layout in
    single|triple|side|stacked|opencode) ;;
    *) layout="" ;;
esac

# 2. CWD picker; dismissed -> fallback directory.
printf -v qroot '%q' "$ROOT"
popup_pick "$SESSION project" "$SESSION project > " "$CHOOSE_PROJECT" "$PROJECT_TMP" \
    "--root $qroot --maxdepth 2"
project="$(tail -n 1 "$PROJECT_TMP" 2>/dev/null || true)"
if [[ -d $project ]]; then
    cwd="$project"
    name="$(basename "$project")"
else
    cwd="$FALLBACK_DIR"
    name=""
fi

# OPENCODE's after-new-window hook splits panes using @project, so update it
# before creating any window there (including the DEV mirror).
if [[ $SESSION == OPENCODE ]] || [[ $SESSION == DEV && -n "$(tmux has-session -t OPENCODE 2>/dev/null && printf yes)" ]]; then
    tmux set-option -t OPENCODE @project "$cwd"
fi

win_args=(-c "$cwd")
[[ -n $name ]] && win_args+=(-n "$name")
win="$(create_window "$SESSION" "$layout" "${win_args[@]}")"
[[ -z $layout ]] || apply_layout "$win" "$layout" "$cwd"

# Mirror a chosen DEV project in OPENCODE with the same layout.
if [[ $SESSION == DEV && -n $name ]] && tmux has-session -t OPENCODE 2>/dev/null; then
    mirror="$(create_window OPENCODE "$layout" -n "$name" -c "$cwd")"
    [[ -z $layout ]] || apply_layout "$mirror" "$layout" "$cwd"
fi
