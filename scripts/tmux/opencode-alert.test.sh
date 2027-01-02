#!/usr/bin/env bash
# Regression checks for opencode-alert.sh against an isolated tmux server and
# a synthetic notifier client registry. The user's sessions are untouched.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ALERT_SCRIPT="$SCRIPT_DIR/opencode-alert.sh"
# tmux Unix socket paths are limited to ~104 bytes on macOS; use /tmp so the
# isolated server path stays short even when TMPDIR is deep (e.g. CI/pty).
TEST_TMP="/tmp"
[[ -w "$TEST_TMP" ]] || TEST_TMP="${TMPDIR:-/tmp}"
SOCKET_DIR="$(mktemp -d "$TEST_TMP/opalert.XXXXXX")"
FAKE_TMP="$(mktemp -d "$TEST_TMP/opalertdata.XXXXXX")"

cleanup() {
    TMUX_TMPDIR="$SOCKET_DIR" tmux -L opalert kill-server 2>/dev/null || true
    rm -rf "$SOCKET_DIR" "$FAKE_TMP"
}
trap cleanup EXIT

export TMUX_TMPDIR="$SOCKET_DIR"
export TMPDIR="$FAKE_TMP"
export TERM=xterm-256color

# Point tmux calls (including those from the alert script) at the isolated server.
export TMUX="$SOCKET_DIR/tmux-$(id -u)/opalert"
SESSION_ID=ses_testalert

# Two windows: window 1 is the app pane we alert on, window 2 is active.
tmux -L opalert new-session -d -s test -n one 'sleep 60'
tmux -L opalert new-window -d -t test -n two 'sleep 60'
tmux -L opalert select-window -t test:2
sleep 0.4

# Point a synthetic notifier client record at the shell of window 1.
SHELL_PID=$(tmux -L opalert display-message -p -t test:1 '#{pane_pid}')
PANES_DIR="$FAKE_TMP/opencode-notifier-$(id -u)/clients"
mkdir -p "$PANES_DIR"
# BSD date has no %3N, so use python for a millisecond timestamp.
NOW_MS=$(python3 -c 'import time; print(int(time.time() * 1000))')
printf '{"pid":%s,"updated":%s,"sessions":["%s"]}\n' \
    "$SHELL_PID" "$NOW_MS" "$SESSION_ID" > "$PANES_DIR/fake.json"

python3 - "$SOCKET_DIR" "$ALERT_SCRIPT" "$SESSION_ID" <<'PY'
import fcntl, os, pty, select, signal, struct, subprocess, sys, termios, time, tomllib
from pathlib import Path

sock, script, session_id = sys.argv[1:]
root = Path(script).resolve().parents[2]
palette = tomllib.loads((root / 'colors/zedro-dracula.toml').read_text())
GREEN = palette['base']['green']
RED = palette['base']['red']
CYAN = palette['base']['cyan']
YELLOW = palette['base']['yellow']
PURPLE = palette['accent']['purple']
SURFACE = palette['accent']['surface']
# Alert glyphs are user-customizable via zd-ui; read the active ones from
# .tmux.conf through zd-ui's own detector instead of assuming !, ✓, ✗.
sys.path.insert(0, str(root / 'scripts/zd-ui'))
import importlib.util
spec = importlib.util.spec_from_file_location('zdui', root / 'scripts/zd-ui/zd-ui.py')
zdui = importlib.util.module_from_spec(spec)
sys.modules['zdui'] = zdui
spec.loader.exec_module(zdui)
alerts = zdui.detect_option(zdui.OPTION_BY_NAME['tmux-alerts'], zdui.load_catalogs())[0]
OK_GLYPH, FAIL_GLYPH, BANG_GLYPH = alerts['ok'], alerts['fail'], alerts['bang']
env = dict(os.environ, TMUX_TMPDIR=sock, TMPDIR=os.environ['TMPDIR'], TERM='xterm-256color')
attach_env = dict(env)
attach_env.pop('TMUX', None)  # avoid tmux's nested-session guard
pid, fd = pty.fork()
if pid == 0:
    os.execvpe('tmux', ['tmux', '-L', 'opalert', 'attach', '-t', 'test'], attach_env)
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack('HHHH', 50, 220, 0, 0))

failures = 0

def drain():
    out = b''
    deadline = time.time() + 0.5
    while time.time() < deadline and select.select([fd], [], [], 0.05)[0]:
        try:
            out += os.read(fd, 65536)
        except OSError:
            break
    return out

def sh(*args):
    return subprocess.check_output(['tmux', '-L', 'opalert', *args], env=env, text=True).strip()

def alert(event):
    return subprocess.check_call([script, event, session_id, 'Test session', 'project'], env=env)

def tab():
    return sh('display-message', '-p', '-t', 'test:1', '#{T:window-status-format}')

def border():
    return sh('display-message', '-p', '-t', 'test:1', '#{T:pane-border-format}')

def check(name, ok, detail=''):
    global failures
    if ok:
        print(f'PASS {name}')
    else:
        print(f'FAIL {name}: {detail}', file=sys.stderr)
        failures += 1

try:
    time.sleep(0.6)
    drain()

    # Question lights up the tab and pane border in cyan (no focus-grabbing text).
    alert('question')
    time.sleep(0.3)
    drain()
    check('question sets @job_done=cyan',
          sh('display-message', '-p', '-t', 'test:1', '#{@job_done}') == CYAN)
    check('question sets @pane_alert',
          sh('display-message', '-p', '-t', 'test:1', '#{@pane_alert}') == 'yes')
    check('question renders cyan tab with alert glyph',
          f'bg={CYAN}, fg={SURFACE}' in tab() and f'{BANG_GLYPH} 1: one' in tab(), tab())
    check('question renders cyan pane border with alert glyph',
          f'fg={CYAN}' in border() and f'{BANG_GLYPH} sleep' in border(), border())
    check('status bar stays one row high',
          sh('show-options', '-gv', 'status') == 'on',
          f'status={sh("show-options", "-gv", "status")}')

    # Selecting the window clears both options and restores normal colors.
    sh('select-window', '-t', 'test:1')
    time.sleep(0.6)
    drain()
    check('selecting window clears @job_done',
          sh('display-message', '-p', '-t', 'test:1', '#{@job_done}') == '')
    check('selecting window clears @pane_alert',
          sh('display-message', '-p', '-t', 'test:1', '#{@pane_alert}') == '')
    check('selecting window restores purple tab',
          f'bg={PURPLE}, fg={YELLOW}' in tab() and '1: one' in tab() and BANG_GLYPH not in tab(), tab())
    check('selecting window restores normal pane border',
          f'{BANG_GLYPH} sleep' not in border(), border())

    # Completion and error use the existing green/✓ and red/✗ states.
    sh('select-window', '-t', 'test:2')
    time.sleep(0.4)
    drain()
    alert('complete')
    time.sleep(0.2)
    drain()
    check('complete sets green with success glyph',
          sh('display-message', '-p', '-t', 'test:1', '#{@job_done}') == GREEN
          and f'bg={GREEN}, fg={SURFACE}' in tab() and f'{OK_GLYPH} 1: one' in tab(), tab())
    sh('select-window', '-t', 'test:1')
    time.sleep(0.4)
    drain()
    check('success tab clears on selection',
          sh('display-message', '-p', '-t', 'test:1', '#{@job_done}') == ''
          and f'bg={PURPLE}, fg={YELLOW}' in tab(), tab())

    sh('select-window', '-t', 'test:2')
    time.sleep(0.4)
    drain()
    alert('error')
    time.sleep(0.2)
    drain()
    check('error sets red with failure glyph',
          sh('display-message', '-p', '-t', 'test:1', '#{@job_done}') == RED
          and f'bg={RED}, fg={SURFACE}' in tab() and f'{FAIL_GLYPH} 1: one' in tab(), tab())
    sh('select-window', '-t', 'test:1')
    time.sleep(0.4)
    drain()
    check('error tab clears on selection',
          sh('display-message', '-p', '-t', 'test:1', '#{@job_done}') == ''
          and f'bg={PURPLE}, fg={YELLOW}' in tab(), tab())

    # No alert when the target pane is already active.
    alert('question')
    time.sleep(0.2)
    drain()
    check('active pane does not alert',
          sh('display-message', '-p', '-t', 'test:1', '#{@job_done}') == ''
          and sh('display-message', '-p', '-t', 'test:1', '#{@pane_alert}') == '')

    # A world-writable client registry under /tmp must not be trusted.
    sh('select-window', '-t', 'test:2')
    os.chmod(os.path.join(os.environ['TMPDIR'], f'opencode-notifier-{os.getuid()}', 'clients'), 0o777)
    alert('question')
    time.sleep(0.2)
    drain()
    check('world-writable client registry is ignored',
          sh('display-message', '-p', '-t', 'test:1', '#{@job_done}') == '')
finally:
    os.kill(pid, signal.SIGKILL)
    os.waitpid(pid, 0)

sys.exit(failures)
PY
