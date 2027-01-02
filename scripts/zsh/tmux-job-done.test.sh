#!/usr/bin/env bash
# Regression checks for the tmux finished-job color alert.
# Runs against an isolated tmux server and a minimal ZDOTDIR so the user's
# sessions and shell config are untouched.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# isolated server path stays short even when TMPDIR is deep (e.g. CI/pty).
TEST_TMP="/tmp"
[[ -w "$TEST_TMP" ]] || TEST_TMP="${TMPDIR:-/tmp}"
SOCKET_DIR="$(mktemp -d "$TEST_TMP/opjobdone.XXXXXX")"
ZDOT_DIR="$(mktemp -d "${TMPDIR:-/tmp}/opencode/zdot-job-done.XXXXXX")"

cleanup() {
    TMUX_TMPDIR="$SOCKET_DIR" tmux -L jobdone kill-server 2>/dev/null || true
    rm -rf "$SOCKET_DIR" "$ZDOT_DIR"
}
trap cleanup EXIT

cat > "$ZDOT_DIR/.zshrc" <<EOF
source $SCRIPT_DIR/tmux-job-done.zsh
EOF

export TMUX_TMPDIR="$SOCKET_DIR"
export TERM=xterm-256color

tmux -L jobdone new-session -d -s test -n one 'sleep 60'
tmux -L jobdone new-window -d -t test -n two \
    "env ZDOTDIR=$ZDOT_DIR TMUX_JOB_DONE_MIN_SECONDS=1 /bin/zsh"

python3 - "$SOCKET_DIR" "$SCRIPT_DIR/../.." <<'PY'
import fcntl, os, pty, select, signal, struct, subprocess, sys, termios, time, tomllib
from pathlib import Path

sock, root = sys.argv[1], Path(sys.argv[2]).resolve()
palette = tomllib.loads((root / 'colors/zedro-dracula.toml').read_text())
# Alert glyphs are user-customizable via zd-ui.
sys.path.insert(0, str(root / 'scripts/zd-ui'))
import importlib.util
spec = importlib.util.spec_from_file_location('zdui', root / 'scripts/zd-ui/zd-ui.py')
zdui = importlib.util.module_from_spec(spec)
sys.modules['zdui'] = zdui
spec.loader.exec_module(zdui)
alerts = zdui.detect_option(zdui.OPTION_BY_NAME['tmux-alerts'], zdui.load_catalogs())[0]
OK_GLYPH, FAIL_GLYPH = alerts['ok'].encode(), alerts['fail'].encode()
GREEN = palette['base']['green']
RED = palette['base']['red']
def bg_sgr(color):
    r, g, b = (int(color[i:i + 2], 16) for i in (1, 3, 5))
    variants = [f'\x1b[48;2;{r};{g};{b}m'.encode()]
    # 256-color clients emit the nearest xterm cube entry instead of RGB escapes.
    levels = (0, 95, 135, 175, 215, 255)
    cube = [min(range(6), key=lambda i: abs(levels[i] - c)) for c in (r, g, b)]
    variants.append(f'\x1b[48;5;{16 + 36 * cube[0] + 6 * cube[1] + cube[2]}m'.encode())
    return variants
GREEN_BG = bg_sgr(GREEN)
RED_BG = bg_sgr(RED)
env = dict(os.environ, TMUX_TMPDIR=sock, TERM='xterm-256color')
pid, fd = pty.fork()
if pid == 0:
    os.execvpe('tmux', ['tmux', '-L', 'jobdone', 'attach', '-t', 'test'], env)
# A real-width pty is needed so tmux's status bar renders inactive tabs.
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack('HHHH', 50, 220, 0, 0))

failures = 0

def drain():
    out = b''
    while select.select([fd], [], [], 0.1)[0]:
        try:
            out += os.read(fd, 65536)
        except OSError:
            break
    return out

def sh(*args):
    return subprocess.check_output(['tmux', '-L', 'jobdone', *args], env=env, text=True)

def job_done(window):
    return sh('display-message', '-p', '-t', f'test:{window}', '#{@job_done}').strip()

def pane_cmd():
    return sh('display-message', '-p', '-t', 'test:2', '#{pane_current_command}').strip()

def wait_for(pred, timeout=2.0, interval=0.05):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        if pred():
            return True
        time.sleep(interval)
    return False

def check(name, ok, detail=''):
    global failures
    if ok:
        print(f'PASS {name}')
    else:
        print(f'FAIL {name}: {detail}', file=sys.stderr)
        failures += 1

try:
    time.sleep(0.3)
    sh('select-window', '-t', 'test:1')
    drain()

    # Quick command in an inactive window must not mark the tab.
    sh('send-keys', '-l', '-t', 'test:2', 'echo quick')
    sh('send-keys', '-t', 'test:2', 'Enter')
    wait_for(lambda: pane_cmd() == 'zsh', timeout=1.0)
    time.sleep(0.1)
    check('quick command does not mark tab', job_done(2) == '', f'@job_done={job_done(2)}')

    # Successful long command in an inactive window marks it green with ✓.
    sh('send-keys', '-l', '-t', 'test:2', 'sleep 1.1')
    sh('send-keys', '-t', 'test:2', 'Enter')
    wait_for(lambda: job_done(2) == GREEN, timeout=2.0)
    time.sleep(0.1)
    before = drain()
    check('success marks @job_done=green', job_done(2) == GREEN, f'@job_done={job_done(2)}')
    check('success tab renders green', any(v in before for v in GREEN_BG), 'no green bg in status line')
    check('success tab shows success glyph', OK_GLYPH in before, 'no success glyph in status line')

    # Selecting the window clears the marker and restores normal color.
    sh('select-window', '-t', 'test:2')
    wait_for(lambda: job_done(2) == '', timeout=1.0)
    time.sleep(0.1)
    after = drain()
    check('selecting window clears @job_done', job_done(2) == '', f'@job_done={job_done(2)}')
    check('selected tab restores normal color',
          OK_GLYPH not in after and FAIL_GLYPH not in after and not any(v in after for v in RED_BG),
          'alert marker or red bg still in status line')

    # Failed long command in an inactive window marks it red with ✗.
    sh('select-window', '-t', 'test:1')
    sh('send-keys', '-l', '-t', 'test:2', 'sleep 1.1; false')
    sh('send-keys', '-t', 'test:2', 'Enter')
    wait_for(lambda: job_done(2) == RED, timeout=2.0)
    time.sleep(0.1)
    failed = drain()
    check('failure marks @job_done=red', job_done(2) == RED, f'@job_done={job_done(2)}')
    check('failure tab renders red', any(v in failed for v in RED_BG), 'no red bg in status line')
    check('failure tab shows failure glyph', FAIL_GLYPH in failed, 'no failure glyph in status line')

    sh('select-window', '-t', 'test:2')
    wait_for(lambda: job_done(2) == '', timeout=1.0)
    time.sleep(0.1)
    drain()
    check('selecting failed window clears @job_done', job_done(2) == '', f'@job_done={job_done(2)}')

    # Long command in the active window does not mark the tab.
    sh('send-keys', '-l', '-t', 'test:2', 'sleep 1.1')
    sh('send-keys', '-t', 'test:2', 'Enter')
    wait_for(lambda: pane_cmd() == 'zsh', timeout=2.0)
    time.sleep(0.1)
    drain()
    check('finished job in active window does not mark tab',
          job_done(2) == '', f'@job_done={job_done(2)}')
finally:
    os.kill(pid, signal.SIGKILL)
    os.waitpid(pid, 0)

sys.exit(failures)
PY
