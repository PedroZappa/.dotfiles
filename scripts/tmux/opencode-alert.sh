#!/usr/bin/env bash
# Called by @mohak34/opencode-notifier's `command` channel:
#   opencode-alert.sh <event> <sessionID> <sessionTitle> <projectName>
#
# Maps the session to its tmux pane (via the notifier's client registry and the
# opencode process's TMUX_PANE) and sets the same @job_done window option used
# by scripts/zsh/tmux-job-done.zsh, plus a @pane_alert pane option. ~/.tmux.conf
# clears both when the pane/window is selected.
set -u

# Palette hex values come from colors/zedro-dracula.toml (generated).
# shellcheck source=../colors.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/colors.sh"

event=${1:-}
session_id=${2:-}

case "$event" in
  question|permission) color="$ZD_BASE_CYAN" pane_alert=yes ;;
  complete|plan_exit)  color="$ZD_BASE_GREEN" pane_alert= ;;
  error)               color="$ZD_BASE_RED" pane_alert= ;;
  *)                   exit 0 ;;
esac

clients_dir="${TMPDIR:-/tmp}/opencode-notifier-$(id -u)/clients"
# A UID-only directory under /tmp can be pre-created by another local user.
# Only trust the registry when this user owns it and it is not group/world writable.
if [[ -d $clients_dir ]]; then
  if [[ "$(uname -s)" == Darwin ]]; then
    dir_owner="$(stat -f '%Su' "$clients_dir")"
    dir_mode="$(stat -f '%Lp' "$clients_dir")"
  else
    dir_owner="$(stat -c '%U' "$clients_dir")"
    dir_mode="$(stat -c '%a' "$clients_dir")"
  fi
  [[ $dir_owner == "$(id -un)" && $((8#$dir_mode & 022)) -eq 0 ]] || exit 0
fi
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

pane=''
if [[ -r "/proc/$pid/environ" ]]; then
  pane=$(tr '\0' '\n' < "/proc/$pid/environ" 2>/dev/null | sed -n 's/^TMUX_PANE=//p' | head -1)
else
  # macOS has no /proc and ps does not expose other processes' environments.
  # Walk ancestors of each tmux pane's shell PID instead.
  while read -r pane_id pane_pid; do
    ancestor=$pid
    for (( depth = 0; depth < 16; depth++ )); do
      [[ $ancestor == "$pane_pid" ]] && { pane=$pane_id; break 2; }
      ancestor=$(ps -o ppid= -p "$ancestor" 2>/dev/null | tr -d ' ')
      [[ -z $ancestor || $ancestor == 1 ]] && break
    done
  done < <(tmux list-panes -a -F '#{pane_id} #{pane_pid}' 2>/dev/null)
fi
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
