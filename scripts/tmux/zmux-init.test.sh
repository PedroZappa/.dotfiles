#!/usr/bin/env bash
# Regression checks for window naming and the OPENCODE window layout in
# zmux-init.sh. Runs the real script against isolated tmux servers so the
# user's sessions are untouched.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INIT_SCRIPT="$SCRIPT_DIR/zmux-init.sh"
SOCKET_DIR="$(mktemp -d "${TMPDIR:-/tmp}/opencode/zmux-test.XXXXXX")"
DEFAULT_SOCKET_DIR="$(mktemp -d "${TMPDIR:-/tmp}/opencode/zmux-default.XXXXXX")"

cleanup() {
    TMUX_TMPDIR="$SOCKET_DIR" tmux kill-server 2>/dev/null || true
    TMUX_TMPDIR="$DEFAULT_SOCKET_DIR" tmux kill-server 2>/dev/null || true
    rm -rf "$SOCKET_DIR" "$DEFAULT_SOCKET_DIR"
}
trap cleanup EXIT

export TMUX_TMPDIR="$SOCKET_DIR"
unset TMUX

# Stub opencode/cava so the hook commands can be observed without starting
# the real apps.
STUB_DIR="$SOCKET_DIR/stubs"
mkdir -p "$STUB_DIR"
for app in opencode cava; do
    printf '#!/usr/bin/env bash\nexec sleep 60\n' > "$STUB_DIR/$app"
    chmod +x "$STUB_DIR/$app"
done
export PATH="$STUB_DIR:$PATH"

bash "$INIT_SCRIPT" -n -w dev,strudel,opencode -a NONEXISTENT >/dev/null 2>&1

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

# opencode must be part of DEFAULT_WORKSPACES.
TMUX_TMPDIR="$DEFAULT_SOCKET_DIR" bash "$INIT_SCRIPT" -n -a NONEXISTENT >/dev/null 2>&1
if TMUX_TMPDIR="$DEFAULT_SOCKET_DIR" tmux has-session -t OPENCODE 2>/dev/null; then
    printf 'PASS default workspaces include opencode\n'
else
    printf 'FAIL default workspaces do not include opencode\n' >&2
    failures=$((failures + 1))
fi

assert_opencode_layout() {
    local target=$1 expected_cwd=$2
    local -a lines
    mapfile -t lines < <(tmux list-panes -t "$target" -F '#{pane_index} #{pane_width} #{pane_height} #{pane_top} #{pane_current_path}')

    local ok=true
    if [[ ${#lines[@]} -ne 3 ]]; then
        ok=false
    else
        local _ main_w main_h main_top main_cwd
        local _ left_w left_h left_top left_cwd
        local _ right_w right_h right_top right_cwd
        read -r _ main_w main_h main_top main_cwd <<< "${lines[0]}"
        read -r _ left_w left_h left_top left_cwd <<< "${lines[1]}"
        read -r _ right_w right_h right_top right_cwd <<< "${lines[2]}"
        [[ $main_h -gt 2 && $left_h -eq 2 && $right_h -eq 2 ]] || ok=false
        [[ $left_top -gt $main_top && $left_top -eq $right_top ]] || ok=false
        [[ $((main_w - left_w - right_w)) -le 1 ]] || ok=false
        [[ $((left_w - right_w)) -le 1 && $((right_w - left_w)) -le 1 ]] || ok=false
        [[ $main_cwd == "$expected_cwd" && $left_cwd == "$expected_cwd" && $right_cwd == "$expected_cwd" ]] || ok=false
    fi

    if [[ $ok == true ]]; then
        printf 'PASS %s: 3-pane opencode layout\n' "$target"
    else
        printf 'FAIL %s: expected 3-pane opencode layout, got:\n%s\n' "$target" "${lines[*]}" >&2
        failures=$((failures + 1))
    fi
}

wait_for_command() {
    local target=$1 expected=$2 i
    for ((i = 0; i < 40; i++)); do
        [[ "$(tmux display-message -p -t "$target" '#{pane_current_command}')" == "$expected" ]] && return 0
        sleep 0.1
    done
    return 1
}

# Initial OPENCODE window and a newly created window both get the layout.
assert_opencode_layout OPENCODE:1 "$HOME"
tmux new-window -t OPENCODE -c "$HOME"
assert_opencode_layout OPENCODE:2 "$HOME"

# Main pane runs opencode, bottom-left runs cava, bottom-right is a shell.
if wait_for_command OPENCODE:1.1 sleep && wait_for_command OPENCODE:1.2 sleep \
    && [[ "$(tmux display-message -p -t OPENCODE:1.3 '#{pane_current_command}')" == zsh ]]; then
    printf 'PASS OPENCODE:1 runs opencode + cava + shell\n'
else
    printf 'FAIL OPENCODE:1 pane commands: %s\n' \
        "$(tmux list-panes -t OPENCODE:1 -F '#{pane_index}=#{pane_current_command}')" >&2
    failures=$((failures + 1))
fi

# Other sessions keep normal single-pane windows.
tmux new-window -t DEV -c "$HOME"
dev_panes="$(tmux list-panes -t DEV:2 -F '#{pane_index}' | wc -l)"
if [[ $dev_panes -eq 1 ]]; then
    printf 'PASS DEV:2 has a single pane\n'
else
    printf 'FAIL DEV:2 expected 1 pane, got %s\n' "$dev_panes" >&2
    failures=$((failures + 1))
fi

exit "$failures"
