#!/usr/bin/env bash
# Regression checks for the two-stage <prefix>c pickers (layout then project)
# in dev-new-window.sh. Uses isolated named tmux servers with stub fzf so the
# user's live sessions are untouched.
set -euo pipefail

export TERM=xterm-256color

# util-linux script(1) needs `--` before a command; macOS script(1) rejects it.
SCRIPT_SEP=()
[[ $(uname -s) != Darwin ]] && SCRIPT_SEP=(--)

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
INIT_SCRIPT="$SCRIPT_DIR/zmux-init.sh"
TMUX_CONF="$HOME/.dotfiles/.tmux.conf"
SOCKET_DIR="$(cd "$(mktemp -d "${TMPDIR:-/tmp}/opencode/devwin-test.XXXXXX")" && pwd -P)"

REPOS_FIXTURE="$SOCKET_DIR/repos"
create_repo() {
    mkdir -p "$1"
    git -C "$1" init -q
}
mkdir -p "$REPOS_FIXTURE/STRUDEL"
create_repo "$REPOS_FIXTURE/STRUDEL/strudel.zedro"
create_repo "$REPOS_FIXTURE/42/009_minishell"
export REPOS="$REPOS_FIXTURE/"

SOCKET_BASE="${TMUX:-}"
SOCKET_BASE="${SOCKET_BASE%/*}"
[[ $SOCKET_BASE == */tmux-* ]] || SOCKET_BASE="/private/tmp/tmux-$(id -u)"
SERVER="devwin-$$"
with_server() {
    local server=$1
    shift
    TMUX="$SOCKET_BASE/$server,0,0" "$@"
}

cleanup() {
    unset TMUX
    tmux -L "$SERVER" kill-server 2>/dev/null || true
    rm -rf "$SOCKET_DIR"
}
trap cleanup EXIT
export TMUX="$SOCKET_BASE/$SERVER,0,0"
unset TMUX_PANE

failures=0
fail() {
    printf 'FAIL %s\n' "$1" >&2
    failures=$((failures + 1))
}
pass() {
    printf 'PASS %s\n' "$1"
}

# Stub opencode/cava so explicit opencode layouts can be observed safely.
STUB_DIR="$SOCKET_DIR/stubs"
mkdir -p "$STUB_DIR"
for app in opencode cava; do
    printf '#!/usr/bin/env bash\nexec sleep 60\n' > "$STUB_DIR/$app"
    chmod +x "$STUB_DIR/$app"
done
export PATH="$STUB_DIR:$PATH"
ZDOTDIR_TEST="$SOCKET_DIR/zdotdir"
mkdir -p "$ZDOTDIR_TEST"
printf 'export PATH="%q:$PATH"\n' "$STUB_DIR" > "$ZDOTDIR_TEST/.zshenv"

# Install the same after-new-window hook zmux-init.sh uses, so layout override
# behaviour is checked against the real hook rather than an approximation.
eval "$(sed -n '/^STRUDEL_WINDOW_LAYOUT=/,/^$/p' "$INIT_SCRIPT")"
eval "$(sed -n '/^OPENCODE_WINDOW_LAYOUT=/,/^$/p' "$INIT_SCRIPT")"
# Keep the boot session alive so the isolated server stays up with its hooks.
tmux new-session -d -s _HOLD
tmux set-environment -g PATH "$STUB_DIR:$PATH"
tmux set-environment -g ZDOTDIR "$ZDOTDIR_TEST"
tmux set-hook -g after-new-window "if-shell -F '#{==:#{session_name},OPENCODE}' '$OPENCODE_WINDOW_LAYOUT'; if-shell -F '#{==:#{session_name},STRUDEL}' '$STRUDEL_WINDOW_LAYOUT'"
# Install the real <prefix>c binding from .tmux.conf.
eval "tmux $(grep '^bind c ' "$TMUX_CONF")"

# Stub fzf: chooses a layout ID or a project repo based on marker files, and
# logs both prompt calls in order to fzf-calls.log.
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
case $prompt in
    *"layout >"*) kind=layout ;;
    *"project >"*) kind=project ;;
    *) exit 0 ;;
esac
choice_file="$stub_dir/$kind-choice"
choice="$(cat "$choice_file" 2>/dev/null || printf 'dismiss')"
printf '%s:%s\n' "$kind" "$choice" >> "$stub_dir/fzf-calls.log"
if [[ $choice == dismiss ]]; then
    exit 130
fi
tee "$stub_dir/candidates-$kind.txt" | while IFS=$'\t' read -r first rest; do
    case $kind in
        layout)
            [[ $first == "$choice" ]] && printf '%s\t%s\n' "$first" "$rest"
            ;;
        project)
            [[ $first == *"$choice"* ]] && printf '%s\t%s\n' "$first" "$rest"
            ;;
    esac
done
exit 0
EOF
chmod +x "$STUB_DIR/fzf"
tmux set-environment -g PATH "$STUB_DIR:$PATH"

set_choice() {
    local kind=$1 value=$2
    printf '%s\n' "$value" > "$STUB_DIR/$kind-choice"
    : > "$STUB_DIR/fzf-calls.log"
}

# Resolve the active prefix key so the test follows ~/.config/tmux/omarchy.conf
# (C-Space by default; C-b when prefix2 is enabled).
PREFIX_KEY="$(tmux show-options -gv prefix 2>/dev/null || printf 'C-Space')"
case "$PREFIX_KEY" in
    C-Space|C-@) PREFIX_BYTE='\000' ;;
    C-b) PREFIX_BYTE='\002' ;;
    *) printf 'unsupported tmux prefix: %s\n' "$PREFIX_KEY" >&2; exit 1 ;;
esac

# Trigger <prefix>c on an attached client so display-popup has a client target.
prefix_c() {
    local target=$1
    ( sleep 0.4; printf "${PREFIX_BYTE}c"; sleep 4; printf "${PREFIX_BYTE}d"; sleep 0.3 ) | \
        timeout 12 script -q /dev/null "${SCRIPT_SEP[@]}" \
        tmux attach-session -t "$target" >/dev/null 2>&1 || true
}

assert_pane_count() {
    local target=$1 expected=$2 label=$3
    local actual
    actual="$(tmux list-panes -t "$target" -F '#{pane_index}' | wc -l)"
    if [[ $actual -eq $expected ]]; then
        pass "$label ($expected panes)"
    else
        fail "$label expected $expected panes, got $actual"
    fi
}

assert_all_cwd() {
    local target=$1 expected=$2 label=$3
    local dirs
    dirs="$(tmux list-panes -t "$target" -F '#{pane_current_path}' | sort -u)"
    if [[ $dirs == "$expected" ]]; then
        pass "$label cwd [$expected]"
    else
        fail "$label expected cwd [$expected], got [$dirs]"
    fi
}

assert_side_by_side() {
    local target=$1 label=$2
    local -a lines
    mapfile -t lines < <(tmux list-panes -t "$target" -F '#{pane_width} #{pane_height} #{pane_top}')
    local ok=true
    if [[ ${#lines[@]} -ne 2 ]]; then
        ok=false
    else
        read -r w1 h1 t1 <<< "${lines[0]}"
        read -r w2 h2 t2 <<< "${lines[1]}"
        [[ $t1 -eq $t2 && $h1 -eq $h2 && $((w1 - w2)) -le 1 && $((w2 - w1)) -le 1 ]] || ok=false
    fi
    if [[ $ok == true ]]; then
        pass "$label is side-by-side"
    else
        fail "$label expected side-by-side panes, got [${lines[*]}]"
    fi
}

assert_three_pane() {
    local target=$1 expected=$2 label=$3
    local -a lines
    mapfile -t lines < <(tmux list-panes -t "$target" -F '#{pane_width} #{pane_height} #{pane_top} #{pane_current_path}')
    local ok=true
    if [[ ${#lines[@]} -ne 3 ]]; then
        ok=false
    else
        local w1 h1 t1 c1 w2 h2 t2 c2 w3 h3 t3 c3
        read -r w1 h1 t1 c1 <<< "${lines[0]}"
        read -r w2 h2 t2 c2 <<< "${lines[1]}"
        read -r w3 h3 t3 c3 <<< "${lines[2]}"
        [[ $h1 -gt 2 && $h2 -eq 2 && $h3 -eq 2 ]] || ok=false
        [[ $t2 -gt $t1 && $t2 -eq $t3 ]] || ok=false
        [[ $((w1 - w2 - w3)) -le 1 ]] || ok=false
        [[ $c1 == "$expected" && $c2 == "$expected" && $c3 == "$expected" ]] || ok=false
    fi
    if [[ $ok == true ]]; then
        pass "$label has main + 2 bottom panes in [$expected]"
    else
        fail "$label expected 3-pane layout in [$expected], got [${lines[*]}]"
    fi
}

assert_calls() {
    local expected=$1 label=$2
    local actual
    actual="$(tr '\n' ',' < "$STUB_DIR/fzf-calls.log")"
    if [[ $actual == "$expected" ]]; then
        pass "$label picker order [$expected]"
    else
        fail "$label expected calls [$expected], got [$actual]"
    fi
}

# ---------------------------------------------------------------------------
# 1. DEV: explicit layout + project, in that order; OPENCODE mirror follows.
# ---------------------------------------------------------------------------
CHOSEN="$REPOS_FIXTURE/42/009_minishell"
tmux new-session -d -s DEV -c "$HOME"
tmux new-session -d -s OPENCODE -c "$HOME"
set_choice layout side
printf '009_minishell\n' > "$STUB_DIR/project-choice"
prefix_c DEV
assert_calls 'layout:side,project:009_minishell,' 'DEV explicit layout'
assert_pane_count DEV:2 2 'DEV:2'
assert_side_by_side DEV:2 'DEV:2'
assert_all_cwd DEV:2 "$CHOSEN" 'DEV:2'
if [[ "$(tmux display-message -p -t DEV:2 '#{window_name}')" == 009_minishell ]]; then
    pass 'DEV:2 named after chosen project'
else
    fail 'DEV:2 was not named after chosen project'
fi
assert_pane_count OPENCODE:2 2 'OPENCODE mirror'
assert_side_by_side OPENCODE:2 'OPENCODE mirror'
assert_all_cwd OPENCODE:2 "$CHOSEN" 'OPENCODE mirror'
# The temporary session hook must be cleaned up after an explicit layout.
if [[ -z "$(tmux show-hooks -t DEV 2>/dev/null | grep 'after-new-window' || true)" ]]; then
    pass 'DEV session hook restored after explicit layout'
else
    fail 'DEV session hook left behind after explicit layout'
fi

# ---------------------------------------------------------------------------
# 2. DEV: explicit single layout, dismissed project -> current pane's CWD.
# ---------------------------------------------------------------------------
FALLBACK="$SOCKET_DIR/local cwd"
mkdir -p "$FALLBACK"
tmux new-window -t DEV -c "$FALLBACK"
fallback_index="$(tmux list-windows -t DEV -F '#{window_index}' | tail -n 1)"
set_choice layout single
printf 'dismiss\n' > "$STUB_DIR/project-choice"
opencode_before="$(tmux list-windows -t OPENCODE -F '#I' | wc -l)"
prefix_c "DEV:$fallback_index"
assert_calls 'layout:single,project:dismiss,' 'DEV single layout'
assert_pane_count DEV:"$((fallback_index + 1))" 1 'DEV local default window'
assert_all_cwd DEV:"$((fallback_index + 1))" "$FALLBACK" 'DEV local default window'
if [[ "$(tmux list-windows -t OPENCODE -F '#I' | wc -l)" -eq "$opencode_before" ]]; then
    pass 'dismissed project creates no OPENCODE mirror'
else
    fail 'dismissed project created an OPENCODE mirror'
fi

# ---------------------------------------------------------------------------
# 3. DEV: dismiss both pickers -> plain single pane in current pane's CWD.
# ---------------------------------------------------------------------------
set_choice layout dismiss
printf 'dismiss\n' > "$STUB_DIR/project-choice"
prefix_c "DEV:$fallback_index"
assert_calls 'layout:dismiss,project:dismiss,' 'DEV dismissed both'
assert_pane_count DEV:"$((fallback_index + 2))" 1 'DEV dismissed both'
assert_all_cwd DEV:"$((fallback_index + 2))" "$FALLBACK" 'DEV dismissed both'

# ---------------------------------------------------------------------------
# 4. OPENCODE: explicit single layout overrides the 3-pane hook.
# ---------------------------------------------------------------------------
tmux set-option -t OPENCODE @project "$FALLBACK"
tmux new-window -t '=OPENCODE:' -c "$FALLBACK"
set_choice layout single
printf 'dismiss\n' > "$STUB_DIR/project-choice"
prefix_c OPENCODE
assert_calls 'layout:single,project:dismiss,' 'OPENCODE explicit single'
opencode_last="$(tmux list-windows -t '=OPENCODE:' -F '#{window_index}' | tail -n 1)"
assert_pane_count "OPENCODE:$opencode_last" 1 'OPENCODE:explicit single'
assert_all_cwd "OPENCODE:$opencode_last" "$FALLBACK" 'OPENCODE:explicit single'

# ---------------------------------------------------------------------------
# 5. OPENCODE: dismissed layout keeps its default opencode + cava 3-pane hook.
# ---------------------------------------------------------------------------
set_choice layout dismiss
printf '009_minishell\n' > "$STUB_DIR/project-choice"
prefix_c OPENCODE
assert_calls 'layout:dismiss,project:009_minishell,' 'OPENCODE default layout'
opencode_last="$(tmux list-windows -t '=OPENCODE:' -F '#{window_index}' | tail -n 1)"
assert_three_pane "OPENCODE:$opencode_last" "$CHOSEN" 'OPENCODE:default layout'
assert_all_cwd "OPENCODE:$opencode_last" "$CHOSEN" 'OPENCODE:default layout'
if [[ "$(tmux show-options -v -t OPENCODE @project)" == "$CHOSEN" ]]; then
    pass 'OPENCODE @project updated on project pick'
else
    fail 'OPENCODE @project was not updated on project pick'
fi

# ---------------------------------------------------------------------------
# 6. OPENCODE: explicit 3-pane shells layout uses plain panes, no cava/opencode.
# ---------------------------------------------------------------------------
set_choice layout triple
printf 'dismiss\n' > "$STUB_DIR/project-choice"
prefix_c OPENCODE
assert_calls 'layout:triple,project:dismiss,' 'OPENCODE explicit triple'
opencode_last="$(tmux list-windows -t '=OPENCODE:' -F '#{window_index}' | tail -n 1)"
# The active OPENCODE pane is still in $CHOSEN from the previous case, so the
# dismissed project picker must fall back to that directory.
assert_three_pane "OPENCODE:$opencode_last" "$CHOSEN" 'OPENCODE:explicit triple'
cmds="$(tmux list-panes -t "OPENCODE:$opencode_last" -F '#{pane_current_command}' | sort -u)"
if [[ $cmds == zsh ]]; then
    pass 'OPENCODE:explicit triple runs plain shells'
else
    fail "OPENCODE:explicit triple expected plain shells, got [$cmds]"
fi

# ---------------------------------------------------------------------------
# 7. STRUDEL: dismiss both -> STRUDEL root + 3-pane plain shells.
# ---------------------------------------------------------------------------
tmux new-session -d -s STRUDEL -c "$REPOS_FIXTURE/STRUDEL"
set_choice layout dismiss
printf 'dismiss\n' > "$STUB_DIR/project-choice"
prefix_c STRUDEL
assert_calls 'layout:dismiss,project:dismiss,' 'STRUDEL dismissed both'
assert_three_pane STRUDEL:2 "$REPOS_FIXTURE/STRUDEL" 'STRUDEL:2'

# ---------------------------------------------------------------------------
# 8. STRUDEL: explicit opencode layout applies opencode + cava in STRUDEL root.
# ---------------------------------------------------------------------------
set_choice layout opencode
printf 'dismiss\n' > "$STUB_DIR/project-choice"
prefix_c STRUDEL
assert_calls 'layout:opencode,project:dismiss,' 'STRUDEL explicit opencode'
assert_three_pane STRUDEL:3 "$REPOS_FIXTURE/STRUDEL" 'STRUDEL:3'
assert_all_cwd STRUDEL:3 "$REPOS_FIXTURE/STRUDEL" 'STRUDEL:3'
for i in $(seq 1 40); do
    cmds="$(tmux list-panes -t STRUDEL:3 -F '#{pane_current_command}' | sort -u)"
    [[ $cmds == $'sleep\nzsh' || $(printf '%s\n' "$cmds" | wc -l) -eq 2 ]] && break
    sleep 0.1
done
if [[ "$(tmux list-panes -t STRUDEL:3 -F '#{pane_current_command}' | sort -u)" == $'sleep\nzsh' ]]; then
    pass 'STRUDEL:3 runs opencode + cava stubs + shell'
else
    fail "STRUDEL:3 commands: $(tmux list-panes -t STRUDEL:3 -F '#{pane_current_command}' | sort -u)"
fi

# ---------------------------------------------------------------------------
# 9. choose-layout.sh direct contract checks.
# ---------------------------------------------------------------------------
help_text="$("$SCRIPT_DIR/choose-layout.sh" --help)"
for id in single triple side stacked opencode; do
    if [[ $help_text == *"$id"* ]] || grep -q "$id" "$SCRIPT_DIR/choose-layout.sh"; then
        pass "choose-layout.sh defines [$id]"
    else
        fail "choose-layout.sh missing [$id]"
    fi
done
if "$SCRIPT_DIR/choose-layout.sh" --unknown 2>/dev/null; then
    fail 'choose-layout.sh accepted unknown option'
else
    pass 'choose-layout.sh rejects unknown option'
fi

printf '\n'
if [[ $failures -eq 0 ]]; then
    printf 'ALL TESTS PASSED\n'
else
    printf '%s FAILURE(S)\n' "$failures" >&2
    exit 1
fi
