#!/usr/bin/env bash
# Regression checks for DEV/STRUDEL/OPENCODE project pickers, 3-pane layouts,
# and the DEV <prefix>c mirror binding in zmux-init.sh. Runs the real script
# against isolated named tmux servers so the user's sessions are untouched.
set -euo pipefail

# PTY-based attach/picker checks need a terminfo with clear support.
export TERM=xterm-256color

# util-linux script(1) needs `--` before a command; macOS script(1) rejects it.
SCRIPT_SEP=()
[[ $(uname -s) != Darwin ]] && SCRIPT_SEP=(--)

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INIT_SCRIPT="$SCRIPT_DIR/zmux-init.sh"
TMUX_CONF="$HOME/.dotfiles/.tmux.conf"
# Canonicalize so pane cwd paths match on macOS (/var is a symlink to /private/var).
SOCKET_DIR="$(cd "$(mktemp -d "${TMPDIR:-/tmp}/opencode/zmux-test.XXXXXX")" && pwd -P)"

# Self-contained repo fixture via REPOS so the tests do not depend on the
# user's real ~/C0D3 directory layout or repo counts.
REPOS_FIXTURE="$SOCKET_DIR/repos"
create_repo() {
    mkdir -p "$1"
    git -C "$1" init -q
}
mkdir -p "$REPOS_FIXTURE/STRUDEL"
create_repo "$REPOS_FIXTURE/STRUDEL/strdl-nvim"
create_repo "$REPOS_FIXTURE/STRUDEL/strudel.zedro"
for i in $(seq 1 8); do
    create_repo "$REPOS_FIXTURE/STRUDEL/extra-$i"
done
create_repo "$REPOS_FIXTURE/42/009_minishell"
for i in $(seq 1 60); do
    create_repo "$REPOS_FIXTURE/dev/repo-$i"
done
export REPOS="$REPOS_FIXTURE/"

# macOS tmux ignores TMUX_TMPDIR, so isolate via named sockets (-L) encoded in
# TMUX. Each test phase gets its own server; the user's sessions are untouched.
SOCKET_BASE="${TMUX:-}"
SOCKET_BASE="${SOCKET_BASE%/*}"
[[ $SOCKET_BASE == */tmux-* ]] || SOCKET_BASE="/private/tmp/tmux-$(id -u)"
TMUX_SERVER="zmux-test-$$"
TMUX_SERVER_DEFAULT="zmux-default-$$"
TMUX_SERVER_PICKER="zmux-picker-$$"
TMUX_SERVER_OPENCODE="zmux-opencode-$$"
TMUX_SERVER_RC="zmux-rc-$$"
with_server() {
    local server=$1
    shift
    TMUX="$SOCKET_BASE/$server,0,0" "$@"
}

cleanup() {
    unset TMUX
    for server in "$TMUX_SERVER" "$TMUX_SERVER_DEFAULT" "$TMUX_SERVER_PICKER" "$TMUX_SERVER_OPENCODE" "$TMUX_SERVER_RC"; do
        tmux -L "$server" kill-server 2>/dev/null || true
    done
    rm -rf "$SOCKET_DIR"
}
trap cleanup EXIT

export TMUX="$SOCKET_BASE/$TMUX_SERVER,0,0"
unset TMUX_PANE

# Stub opencode/cava so the hook commands can be observed without starting
# the real apps.
STUB_DIR="$SOCKET_DIR/stubs"
mkdir -p "$STUB_DIR"
for app in opencode cava; do
    printf '#!/usr/bin/env bash\nexec sleep 60\n' > "$STUB_DIR/$app"
    chmod +x "$STUB_DIR/$app"
done
export PATH="$STUB_DIR:$PATH"
# tmux hooks and panes resolve commands from the server's global environment.
# An isolated ZDOTDIR stops the user's .zshenv from prepending its own PATH
# ahead of the stubs (and prevents launching the real opencode/cava).
ZDOTDIR_TEST="$SOCKET_DIR/zdotdir"
mkdir -p "$ZDOTDIR_TEST"
printf 'export PATH="%q:$PATH"\n' "$STUB_DIR" > "$ZDOTDIR_TEST/.zshenv"
tmux new-session -d -s _ZMUX_TEST_BOOT
tmux set-environment -g PATH "$STUB_DIR:$PATH"
tmux set-environment -g ZDOTDIR "$ZDOTDIR_TEST"

failures=0

assert_three_pane_layout() {
    local server=$1 target=$2 expected_cwd=$3 plain=${4:-false}
    local -a lines
    mapfile -t lines < <(with_server "$server" tmux list-panes -t "$target" -F '#{pane_index} #{pane_width} #{pane_height} #{pane_top} #{pane_current_path}')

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

    if [[ $ok == true && $plain == true ]]; then
        local cmds
        cmds="$(with_server "$server" tmux list-panes -t "$target" -F '#{pane_current_command}' | sort -u)"
        [[ $cmds == zsh ]] || ok=false
    fi

    if [[ $ok == true ]]; then
        printf 'PASS %s %s: 3-pane layout in [%s]%s\n' "$server" "$target" "$expected_cwd" "$([[ $plain == true ]] && echo ', plain shells')"
    else
        printf 'FAIL %s %s: expected 3-pane layout in [%s], got:\n%s\n' \
            "$server" "$target" "$expected_cwd" "${lines[*]}" >&2
        failures=$((failures + 1))
    fi
}

assert_session_project() {
    local server=$1 session=$2 expected=$3
    local stored
    stored="$(with_server "$server" tmux show-options -v -t "$session" @project 2>/dev/null || true)"
    if [[ "$stored" == "$expected" ]]; then
        printf 'PASS %s %s @project is set\n' "$server" "$session"
    else
        printf 'FAIL %s %s @project expected [%s], got [%s]\n' "$server" "$session" "$expected" "$stored" >&2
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

# ---------------------------------------------------------------------------
# 1. Non-interactive run with -p override: shared DEV/OPENCODE dir + STRUDEL.
# ---------------------------------------------------------------------------
CHOSEN_PROJECT="$REPOS_FIXTURE/STRUDEL/strdl-nvim"
CHOSEN_NAME='strdl-nvim'
bash "$INIT_SCRIPT" -n -p "$CHOSEN_PROJECT" -w dev,strudel,opencode -a NONEXISTENT >/dev/null 2>&1
tmux kill-session -t _ZMUX_TEST_BOOT 2>/dev/null || true

dev_name="$(tmux display-message -p -t DEV:1 '#{window_name}')"
if [[ "$dev_name" == "$CHOSEN_NAME" ]]; then
    printf 'PASS DEV:1 has a name: [%s]\n' "$dev_name"
else
    printf 'FAIL DEV:1 expected [%s], got [%s]\n' "$CHOSEN_NAME" "$dev_name" >&2
    failures=$((failures + 1))
fi

for session in DEV OPENCODE STRUDEL; do
    assert_session_project "$TMUX_SERVER" "$session" "$CHOSEN_PROJECT"
done

for target in DEV:1; do
    pane_dirs="$(tmux list-panes -t "$target" -F '#{pane_current_path}' | sort -u)"
    if [[ "$pane_dirs" == "$CHOSEN_PROJECT" ]]; then
        printf 'PASS %s panes all in chosen project\n' "$target"
    else
        printf 'FAIL %s panes expected [%s], got [%s]\n' "$target" "$CHOSEN_PROJECT" "$pane_dirs" >&2
        failures=$((failures + 1))
    fi
done
dev_windows="$(tmux list-windows -t DEV | wc -l)"
if [[ $dev_windows -eq 1 ]]; then
    printf 'PASS DEV has a single window\n'
else
    printf 'FAIL DEV expected 1 window, got %s\n' "$dev_windows" >&2
    failures=$((failures + 1))
fi

# STRUDEL's single window uses OPENCODE's 3-pane geometry, with plain shells only.
for target in STRUDEL:1; do
    expected="$CHOSEN_NAME"
    actual="$(tmux display-message -p -t "$target" '#{window_name}')"
    if [[ "$actual" == "$expected" ]]; then
        printf 'PASS %s: [%s]\n' "$target" "$actual"
    else
        printf 'FAIL %s: expected [%s], got [%s]\n' "$target" "$expected" "$actual" >&2
        failures=$((failures + 1))
    fi
    assert_three_pane_layout "$TMUX_SERVER" "$target" "$CHOSEN_PROJECT" plain
done
tmux new-window -t STRUDEL:3 -c "$CHOSEN_PROJECT"
assert_three_pane_layout "$TMUX_SERVER" STRUDEL:3 "$CHOSEN_PROJECT" plain

# OPENCODE keeps its existing layout, including opencode + cava commands.
assert_three_pane_layout "$TMUX_SERVER" OPENCODE:1 "$CHOSEN_PROJECT"
tmux new-window -t OPENCODE -c "$CHOSEN_PROJECT"
assert_three_pane_layout "$TMUX_SERVER" OPENCODE:2 "$CHOSEN_PROJECT"
if wait_for_command OPENCODE:1.1 sleep && wait_for_command OPENCODE:1.2 sleep \
    && [[ "$(tmux display-message -p -t OPENCODE:1.3 '#{pane_current_command}')" == zsh ]]; then
    printf 'PASS OPENCODE:1 runs opencode + cava + shell\n'
else
    printf 'FAIL OPENCODE:1 pane commands: %s\n' \
        "$(tmux list-panes -t OPENCODE:1 -F '#{pane_index}=#{pane_current_command}')" >&2
    failures=$((failures + 1))
fi

# DEV keeps normal single-pane windows.
tmux new-window -t DEV -c "$HOME"
dev_panes="$(tmux list-panes -t DEV:2 -F '#{pane_index}' | wc -l)"
if [[ $dev_panes -eq 1 ]]; then
    printf 'PASS DEV:2 has a single pane\n'
else
    printf 'FAIL DEV:2 expected 1 pane, got %s\n' "$dev_panes" >&2
    failures=$((failures + 1))
fi

# Default workspaces still include opencode.
with_server "$TMUX_SERVER_DEFAULT" bash "$INIT_SCRIPT" -n -a NONEXISTENT >/dev/null 2>&1
if with_server "$TMUX_SERVER_DEFAULT" tmux has-session -t OPENCODE 2>/dev/null; then
    printf 'PASS default workspaces include opencode\n'
else
    printf 'FAIL default workspaces do not include opencode\n' >&2
    failures=$((failures + 1))
fi

# ---------------------------------------------------------------------------
# 2. Interactive pickers: stub fzf to choose repos deterministically under a
#    PTY, and verify scopes and invocation counts.
# ---------------------------------------------------------------------------
cat > "$STUB_DIR/fzf" << 'EOF'
#!/usr/bin/env bash
stub_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
prompt=""
while [[ $# -gt 0 ]]; do
    case $1 in
        --prompt=*) prompt="${1#--prompt=}"; shift ;;
        *) shift ;;
    esac
done
# Ignore non-picker fzf calls such as `fzf --zsh` during pane shell startup.
if [[ $prompt != *"project >"* ]]; then
    exit 0
fi
if [[ -e "$stub_dir/dismiss" ]]; then
    echo dismiss >> "$stub_dir/fzf-calls.log"
    exit 130
fi
if [[ $prompt == STRUDEL* ]]; then
    echo strudel >> "$stub_dir/fzf-calls.log"
    candidates="$stub_dir/candidates-strudel.txt"
    wanted="strudel.zedro"
else
    echo dev >> "$stub_dir/fzf-calls.log"
    candidates="$stub_dir/candidates-dev.txt"
    wanted="42/009_minishell"
fi
tee "$candidates" | while IFS=$'\t' read -r name path; do
    if [[ $name == "$wanted" ]]; then
        printf '%s\t%s\n' "$name" "$path"
    fi
done
EOF
chmod +x "$STUB_DIR/fzf"

# macOS script(1) strips TMUX from its child environment, so re-inject it with
# env inside the PTY to keep the picker run on its isolated server.
SHELL=/bin/bash script -q /dev/null "${SCRIPT_SEP[@]}" env "TMUX=$SOCKET_BASE/$TMUX_SERVER_PICKER,0,0" \
    bash "$INIT_SCRIPT" -w dev,strudel,opencode -a NONEXISTENT >/dev/null 2>&1

assert_picker_scope() {
    local file=$1 min_count=$2 allowed_root=$3 require_outside=$4
    local count=0 bad_git=0 outside=0 outside_strudel=0
    if [[ -s $file ]]; then
        while IFS=$'\t' read -r _ path; do
            [[ -e $path/.git ]] || bad_git=$((bad_git + 1))
            [[ $path == "$allowed_root"* ]] || outside=$((outside + 1))
            [[ $path == "$REPOS_FIXTURE/STRUDEL/"* ]] || outside_strudel=$((outside_strudel + 1))
            count=$((count + 1))
        done < "$file"
    fi
    local label
    label="$(basename "$file")"
    local scope_ok=true
    if [[ $require_outside == true && $outside_strudel -eq 0 ]]; then
        scope_ok=false
    fi
    if [[ $count -ge $min_count && $bad_git -eq 0 && $outside -eq 0 && $scope_ok == true ]]; then
        printf 'PASS %s offered %s git repos in scope\n' "$label" "$count"
    else
        printf 'FAIL %s offered %s repos, %s non-repos, %s outside root\n' \
            "$label" "$count" "$bad_git" "$outside" >&2
        failures=$((failures + 1))
    fi
}

assert_picker_scope "$STUB_DIR/candidates-dev.txt" 60 "$REPOS_FIXTURE" true
assert_picker_scope "$STUB_DIR/candidates-strudel.txt" 8 "$REPOS_FIXTURE/STRUDEL/" false

dev_calls="$(grep -c '^dev$' "$STUB_DIR/fzf-calls.log" || true)"
strudel_calls="$(grep -c '^strudel$' "$STUB_DIR/fzf-calls.log" || true)"
if [[ $dev_calls -eq 1 && $strudel_calls -eq 1 ]]; then
    printf 'PASS shared DEV/OPENCODE pick prompted once, STRUDEL once\n'
else
    printf 'FAIL expected 1 dev + 1 strudel picker call, got %s + %s\n' "$dev_calls" "$strudel_calls" >&2
    failures=$((failures + 1))
fi

DEV_CHOSEN="$REPOS_FIXTURE/42/009_minishell"
STRUDEL_CHOSEN="$REPOS_FIXTURE/STRUDEL/strudel.zedro"
assert_session_project "$TMUX_SERVER_PICKER" DEV "$DEV_CHOSEN"
assert_session_project "$TMUX_SERVER_PICKER" OPENCODE "$DEV_CHOSEN"
assert_session_project "$TMUX_SERVER_PICKER" STRUDEL "$STRUDEL_CHOSEN"
assert_three_pane_layout "$TMUX_SERVER_PICKER" OPENCODE:1 "$DEV_CHOSEN"
assert_three_pane_layout "$TMUX_SERVER_PICKER" STRUDEL:1 "$STRUDEL_CHOSEN" plain
strudel_windows="$(with_server "$TMUX_SERVER_PICKER" tmux list-windows -t STRUDEL | wc -l)"
if [[ "$strudel_windows" -eq 1 ]]; then
    printf 'PASS STRUDEL has a single window\n'
else
    printf 'FAIL STRUDEL expected 1 window, got %s\n' "$strudel_windows" >&2
    failures=$((failures + 1))
fi

# OPENCODE-only startup must still prompt the DEV-scope picker.
: > "$STUB_DIR/fzf-calls.log"
SHELL=/bin/bash script -q /dev/null "${SCRIPT_SEP[@]}" env "TMUX=$SOCKET_BASE/$TMUX_SERVER_OPENCODE,0,0" \
    bash "$INIT_SCRIPT" -w opencode -a NONEXISTENT >/dev/null 2>&1
if [[ "$(grep -c '^dev$' "$STUB_DIR/fzf-calls.log" || true)" -eq 1 ]]; then
    printf 'PASS opencode-only startup prompted the picker\n'
else
    printf 'FAIL opencode-only startup did not prompt the picker\n' >&2
    failures=$((failures + 1))
fi
assert_session_project "$TMUX_SERVER_OPENCODE" OPENCODE "$DEV_CHOSEN"
assert_three_pane_layout "$TMUX_SERVER_OPENCODE" OPENCODE:1 "$DEV_CHOSEN"

# ---------------------------------------------------------------------------
# 3. DEV-only <prefix>c binding: fuzzy pick + mirrored OPENCODE 3-pane window.
# ---------------------------------------------------------------------------
eval "with_server \"$TMUX_SERVER_PICKER\" tmux $(grep '^bind c ' "$TMUX_CONF")"
with_server "$TMUX_SERVER_PICKER" tmux set-environment -g PATH "$STUB_DIR:$PATH"
: > "$STUB_DIR/fzf-calls.log"
( printf '\002c'; sleep 2; printf '\002d'; sleep 0.5 ) | with_server "$TMUX_SERVER_PICKER" \
    timeout 8 script -q /dev/null "${SCRIPT_SEP[@]}" tmux attach-session -t DEV >/dev/null 2>&1 || true

dev_windows="$(with_server "$TMUX_SERVER_PICKER" tmux list-windows -t DEV -F '#W')"
if [[ $dev_windows == *009_minishell* ]]; then
    printf 'PASS <prefix>c in DEV opened chosen project window\n'
else
    printf 'FAIL <prefix>c in DEV did not open chosen project window: [%s]\n' "$dev_windows" >&2
    failures=$((failures + 1))
fi
if [[ "$(grep -c '^dev$' "$STUB_DIR/fzf-calls.log" || true)" -eq 1 ]]; then
    printf 'PASS <prefix>c in DEV prompted the picker\n'
else
    printf 'FAIL <prefix>c in DEV did not prompt the picker\n' >&2
    failures=$((failures + 1))
fi
sleep 0.4  # allow the new window's shell to set its cwd
assert_three_pane_layout "$TMUX_SERVER_PICKER" OPENCODE:2 "$DEV_CHOSEN"

# <prefix>c outside DEV must not prompt the picker or create an OPENCODE mirror.
: > "$STUB_DIR/fzf-calls.log"
opencode_before="$(with_server "$TMUX_SERVER_PICKER" tmux list-windows -t OPENCODE -F '#I' | wc -l)"
( printf '\002c'; sleep 1; printf '\002d'; sleep 0.5 ) | with_server "$TMUX_SERVER_PICKER" \
    timeout 5 script -q /dev/null "${SCRIPT_SEP[@]}" tmux attach-session -t STRUDEL >/dev/null 2>&1 || true
opencode_after="$(with_server "$TMUX_SERVER_PICKER" tmux list-windows -t OPENCODE -F '#I' | wc -l)"
if [[ $((opencode_after - opencode_before)) -eq 0 && ! -s "$STUB_DIR/fzf-calls.log" ]]; then
    printf 'PASS <prefix>c outside DEV has no picker and no mirror\n'
else
    printf 'FAIL <prefix>c outside DEV changed OPENCODE windows or prompted\n' >&2
    failures=$((failures + 1))
fi

# Dismissing the general picker (fzf Esc -> 130) opens a new window in the CWD
# of the pane where <prefix>c was pressed, with no OPENCODE mirror.
FALLBACK_CWD="$SOCKET_DIR/fallback cwd"
mkdir -p "$FALLBACK_CWD"
with_server "$TMUX_SERVER_PICKER" tmux new-window -t DEV -c "$FALLBACK_CWD"
fallback_window="$(with_server "$TMUX_SERVER_PICKER" tmux list-windows -t DEV -F '#{window_index}' | tail -n 1)"
touch "$STUB_DIR/dismiss"
: > "$STUB_DIR/fzf-calls.log"
opencode_before="$(with_server "$TMUX_SERVER_PICKER" tmux list-windows -t OPENCODE -F '#I' | wc -l)"
dev_before="$(with_server "$TMUX_SERVER_PICKER" tmux list-windows -t DEV -F '#I' | wc -l)"
( sleep 0.5; printf '\002c'; sleep 2; printf '\002d'; sleep 0.5 ) | with_server "$TMUX_SERVER_PICKER" \
    timeout 8 script -q /dev/null "${SCRIPT_SEP[@]}" tmux attach-session -t "DEV:$fallback_window" >/dev/null 2>&1 || true

dev_after="$(with_server "$TMUX_SERVER_PICKER" tmux list-windows -t DEV -F '#I' | wc -l)"
opencode_after="$(with_server "$TMUX_SERVER_PICKER" tmux list-windows -t OPENCODE -F '#I' | wc -l)"
if [[ $((dev_after - dev_before)) -eq 1 && $((opencode_after - opencode_before)) -eq 0 \
    && $(grep -c '^dismiss$' "$STUB_DIR/fzf-calls.log" || true) -eq 1 ]]; then
    printf 'PASS dismissed picker created one DEV window with no mirror\n'
else
    printf 'FAIL dismissed picker window counts: DEV %s->%s, OPENCODE %s->%s, dismiss calls %s\n' \
        "$dev_before" "$dev_after" "$opencode_before" "$opencode_after" \
        "$(grep -c '^dismiss$' "$STUB_DIR/fzf-calls.log" || true)" >&2
    failures=$((failures + 1))
fi
fallback_cwd="$(with_server "$TMUX_SERVER_PICKER" tmux list-panes -t DEV:"$((fallback_window + 1))" -F '#{pane_current_path}')"
if [[ $fallback_cwd == "$FALLBACK_CWD" ]]; then
    printf 'PASS dismissed picker fell back to the last selected pane CWD\n'
else
    printf 'FAIL dismissed picker expected CWD [%s], got [%s]\n' "$FALLBACK_CWD" "$fallback_cwd" >&2
    failures=$((failures + 1))
fi

# Same dismissal in OPENCODE keeps its 3 panes in the fallback CWD.
with_server "$TMUX_SERVER_PICKER" tmux new-window -t '=OPENCODE:' -c "$FALLBACK_CWD"
opencode_fallback_win="$(with_server "$TMUX_SERVER_PICKER" tmux list-windows -t '=OPENCODE:' -F '#{window_index}' | tail -n 1)"
: > "$STUB_DIR/fzf-calls.log"
( sleep 0.5; printf '\002c'; sleep 2; printf '\002d'; sleep 0.5 ) | with_server "$TMUX_SERVER_PICKER" \
    timeout 8 script -q /dev/null "${SCRIPT_SEP[@]}" tmux attach-session -t "OPENCODE:$opencode_fallback_win" >/dev/null 2>&1 || true
assert_three_pane_layout "$TMUX_SERVER_PICKER" "OPENCODE:$((opencode_fallback_win + 1))" "$FALLBACK_CWD"
assert_session_project "$TMUX_SERVER_PICKER" OPENCODE "$FALLBACK_CWD"

# Choosing a project in OPENCODE updates its @project so hook splits follow it.
rm -f "$STUB_DIR/dismiss"
: > "$STUB_DIR/fzf-calls.log"
( sleep 0.5; printf '\002c'; sleep 2; printf '\002d'; sleep 0.5 ) | with_server "$TMUX_SERVER_PICKER" \
    timeout 8 script -q /dev/null "${SCRIPT_SEP[@]}" tmux attach-session -t OPENCODE >/dev/null 2>&1 || true
opencode_new="$(with_server "$TMUX_SERVER_PICKER" tmux list-windows -t '=OPENCODE:' -F '#{window_index}' | tail -n 1)"
assert_three_pane_layout "$TMUX_SERVER_PICKER" "OPENCODE:$opencode_new" "$DEV_CHOSEN"
assert_session_project "$TMUX_SERVER_PICKER" OPENCODE "$DEV_CHOSEN"

# In STRUDEL, <prefix>c never prompts and always opens a 3-pane window in the
# STRUDEL/ folder, not the session's @project subfolder.
: > "$STUB_DIR/fzf-calls.log"
strudel_before="$(with_server "$TMUX_SERVER_PICKER" tmux list-windows -t STRUDEL -F '#I' | wc -l)"
opencode_before="$(with_server "$TMUX_SERVER_PICKER" tmux list-windows -t OPENCODE -F '#I' | wc -l)"
( sleep 0.5; printf '\002c'; sleep 1; printf '\002d'; sleep 0.5 ) | with_server "$TMUX_SERVER_PICKER" \
    timeout 8 script -q /dev/null "${SCRIPT_SEP[@]}" tmux attach-session -t STRUDEL >/dev/null 2>&1 || true

strudel_after="$(with_server "$TMUX_SERVER_PICKER" tmux list-windows -t STRUDEL -F '#I' | wc -l)"
opencode_after="$(with_server "$TMUX_SERVER_PICKER" tmux list-windows -t OPENCODE -F '#I' | wc -l)"
if [[ $((strudel_after - strudel_before)) -eq 1 && $((opencode_after - opencode_before)) -eq 0 \
    && ! -s "$STUB_DIR/fzf-calls.log" ]]; then
    printf 'PASS <prefix>c in STRUDEL opened a window with no picker and no mirror\n'
else
    printf 'FAIL <prefix>c in STRUDEL windows %s->%s, OPENCODE %s->%s, picker calls %s\n' \
        "$strudel_before" "$strudel_after" "$opencode_before" "$opencode_after" \
        "$(wc -l < "$STUB_DIR/fzf-calls.log")" >&2
    failures=$((failures + 1))
fi
strudel_new="$(with_server "$TMUX_SERVER_PICKER" tmux list-windows -t STRUDEL -F '#{window_index}' | tail -n 1)"
assert_three_pane_layout "$TMUX_SERVER_PICKER" "STRUDEL:$strudel_new" "$REPOS_FIXTURE/STRUDEL" plain

# ---------------------------------------------------------------------------
# 4. RC session: vault window stays a plain shell, Obsidian is not launched.
# ---------------------------------------------------------------------------
RC_STUB_DIR="$SOCKET_DIR/rc-stubs"
mkdir -p "$RC_STUB_DIR"
printf '#!/usr/bin/env bash\nexit 0\n' > "$RC_STUB_DIR/git"
printf '#!/usr/bin/env bash\nprintf "launched\\n" >> "%q"\n' "$SOCKET_DIR/obsidian-launched" > "$RC_STUB_DIR/obsidian"
chmod +x "$RC_STUB_DIR/git" "$RC_STUB_DIR/obsidian"

RC_ZDOTDIR="$SOCKET_DIR/rc-zdotdir"
mkdir -p "$RC_ZDOTDIR"
printf 'export PATH="%q:$PATH"\n' "$RC_STUB_DIR" > "$RC_ZDOTDIR/.zshenv"

RC_VAULT="$SOCKET_DIR/vault's"
mkdir -p "$RC_VAULT"

with_server "$TMUX_SERVER_RC" tmux new-session -d -s _RC_TEST_BOOT
with_server "$TMUX_SERVER_RC" tmux set-environment -g PATH "$RC_STUB_DIR:$PATH"
with_server "$TMUX_SERVER_RC" tmux set-environment -g ZDOTDIR "$RC_ZDOTDIR"
with_server "$TMUX_SERVER_RC" env OBSIDIAN_VAULT_PATH="$RC_VAULT" \
    PATH="$RC_STUB_DIR:$PATH" bash "$INIT_SCRIPT" -n -w rc -a NONEXISTENT >/dev/null 2>&1
with_server "$TMUX_SERVER_RC" tmux kill-session -t _RC_TEST_BOOT 2>/dev/null || true

rc_window="$(with_server "$TMUX_SERVER_RC" tmux display-message -p -t RC:2 '#{window_name}')"
if [[ $rc_window == obsidian ]]; then
    printf 'PASS RC:2 keeps the obsidian window\n'
else
    printf 'FAIL RC:2 expected [obsidian], got [%s]\n' "$rc_window" >&2
    failures=$((failures + 1))
fi
rc_panes="$(with_server "$TMUX_SERVER_RC" tmux list-panes -t RC:2 -F '#{pane_current_path}')"
if [[ $rc_panes == "$RC_VAULT" ]]; then
    printf 'PASS RC:2 has a single vault shell with an apostrophe in its path\n'
else
    printf 'FAIL RC:2 expected one pane in [%s], got [%s]\n' "$RC_VAULT" "$rc_panes" >&2
    failures=$((failures + 1))
fi
if [[ ! -e $SOCKET_DIR/obsidian-launched ]]; then
    printf 'PASS RC does not launch obsidian automatically\n'
else
    printf 'FAIL RC launched obsidian automatically\n' >&2
    failures=$((failures + 1))
fi
if grep -qF 'git submodule update --init --recursive' "$INIT_SCRIPT" \
    && ! grep -qF 'git submodule update --remote' "$INIT_SCRIPT"; then
    printf 'PASS RC updates submodules at pinned commits\n'
else
    printf 'FAIL RC still advances submodule tips automatically\n' >&2
    failures=$((failures + 1))
fi

exit "$failures"
