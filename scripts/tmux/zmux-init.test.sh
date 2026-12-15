#!/usr/bin/env bash
# Regression checks for window naming in zmux-init.sh.
# Runs the real script against an isolated tmux server so the user's sessions
# are untouched.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INIT_SCRIPT="$SCRIPT_DIR/zmux-init.sh"
SOCKET_DIR="$(mktemp -d "${TMPDIR:-/tmp}/opencode/zmux-test.XXXXXX")"

cleanup() {
    TMUX_TMPDIR="$SOCKET_DIR" tmux kill-server 2>/dev/null || true
    rm -rf "$SOCKET_DIR"
}
trap cleanup EXIT

export TMUX_TMPDIR="$SOCKET_DIR"
unset TMUX

bash "$INIT_SCRIPT" -n -w dev,strudel -a NONEXISTENT >/dev/null 2>&1

failures=0

# DEV:1 used to be empty when zoxide could not resolve DEV_DIR.
dev_name="$(tmux display-message -p -t DEV:1 '#{window_name}')"
if [[ -n "$dev_name" ]]; then
    printf 'PASS DEV:1 has a name: [%s]\n' "$dev_name"
else
    printf 'FAIL DEV:1 has an empty window name\n' >&2
    failures=$((failures + 1))
fi

# Strudel windows used to be named with the literal text ${WINDOW_NAME}.
for target in STRUDEL:1 STRUDEL:2; do
    case "$target" in
        STRUDEL:1) expected='strudel.zedro' ;;
        STRUDEL:2) expected='strdl-nvim' ;;
    esac
    actual="$(tmux display-message -p -t "$target" '#{window_name}')"
    if [[ "$actual" == "$expected" ]]; then
        printf 'PASS %s: [%s]\n' "$target" "$actual"
    else
        printf 'FAIL %s: expected [%s], got [%s]\n' "$target" "$expected" "$actual" >&2
        failures=$((failures + 1))
    fi
done

exit "$failures"
