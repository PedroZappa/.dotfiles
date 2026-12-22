#!/usr/bin/env bash
# Called by @mohak34/opencode-notifier's `command` channel:
#   opencode-alert.sh <event> <sessionID> <sessionTitle> <projectName>
#
# Maps the session to its tmux pane (via the notifier's client registry and the
# opencode process's TMUX_PANE) and sets the same @job_done window option used
# by scripts/zsh/tmux-job-done.zsh, plus a @pane_alert pane option. ~/.tmux.conf
# clears both when the pane/window is selected.
set -u

event=${1:-}
session_id=${2:-}
title=${3:-}
project=${4:-}

case "$event" in
  question|permission)
    color=cyan pane_alert=yes notify=1
    popup_style='bg=black,fg=cyan,bold'
    label=${title:-$project}
    msg="? Opencode needs your input${label:+: $label}"
    ;;
  complete|plan_exit)
    color=green pane_alert= notify=0
    ;;
  error)
    color=red pane_alert= notify=1
    popup_style='bg=black,fg=red,bold'
    label=${title:-$project}
    msg="! Opencode failed${label:+: $label}"
    ;;
  *)
    exit 0
    ;;
esac

clients_dir="${TMPDIR:-/tmp}/opencode-notifier-$(id -u)/clients"
pid=$(python3 - "$clients_dir" "$session_id" <<'PY' 2>/dev/null || true
import glob, json, os, sys
clients_dir, session_id = sys.argv[1:]
best = None
for path in glob.glob(os.path.join(clients_dir, "*.json")):
    try:
        with open(path) as f:
            data = json.load(f)
    except (OSError, ValueError):
        continue
    if session_id and session_id in data.get("sessions", []):
        updated = data.get("updated", 0)
        if best is None or updated > best[0]:
            best = (updated, data.get("pid"))
if best and best[1]:
    print(best[1])
PY
)
[[ -n $pid ]] || exit 0

pane=$(tr '\0' '\n' < "/proc/$pid/environ" 2>/dev/null | sed -n 's/^TMUX_PANE=//p' | head -1)
[[ -n $pane ]] || exit 0
tmux display-message -p -t "$pane" '#{pane_id}' >/dev/null 2>&1 || exit 0

# Skip if this pane is currently on screen: the user is already looking at it.
# Scope by session_id so another tmux server sharing a pane ID cannot match.
sess=$(tmux display-message -p -t "$pane" '#{session_id}') || exit 0
state=$(tmux list-panes -a -F '#{session_id} #{pane_id}#{window_active}#{pane_active}' 2>/dev/null) || exit 0
while IFS= read -r line; do
  [[ $line == "${sess} ${pane}11" ]] && exit 0
done <<< "$state"

tmux set-option -wq -t "$pane" @job_done "$color"
tmux set-option -pq -t "$pane" @pane_alert "$pane_alert"
# Force attached clients to redraw the status line and pane borders now.
while IFS= read -r client; do
  [[ -n $client ]] && tmux refresh-client -t "$client" 2>/dev/null || true
done < <(tmux list-clients -F '#{client_name}' 2>/dev/null)
if (( notify )); then
  # Compact popup on the line just below the top status bar, right-aligned.
  # -c is needed so tmux computes R/S against the real client size, not 80x24.
  sess_name=$(tmux display-message -p -t "$pane" '#{session_name}' 2>/dev/null) || exit 0
  client=$(tmux list-clients -F '#{client_name} #{client_session}' 2>/dev/null |
    awk -v s="$sess_name" '$2 == s { print $1; exit }')
  [[ -n $client ]] || exit 0
  client_width=$(tmux display-message -p -c "$client" '#{client_width}' 2>/dev/null) || client_width=80
  width=$(( ${#msg} + 4 ))
  (( width < 28 )) && width=28
  (( width > 70 )) && width=70
  (( width > client_width - 4 )) && width=$(( client_width - 4 ))
  (( width < 10 )) && width=10
  tmux display-popup -E -B -y S -x R -w "$width" -h 2 \
    -s "$popup_style" -c "$client" -e "MSG=$msg" \
    'printf "%s\n" "$MSG"; sleep 5' >/dev/null 2>&1 &
fi
