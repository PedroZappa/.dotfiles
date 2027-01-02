#!/usr/bin/env bash
# Regression checks for dynamic inactive-tab name truncation.
# Runs against an isolated tmux server using the user's ~/.tmux.conf.
set -euo pipefail

# isolated server path stays short even when TMPDIR is deep (e.g. CI/pty).
TEST_TMP="/tmp"
[[ -w "$TEST_TMP" ]] || TEST_TMP="${TMPDIR:-/tmp}"
SOCKET_DIR="$(mktemp -d "$TEST_TMP/optrunc.XXXXXX")"
cleanup() {
    TMUX_TMPDIR="$SOCKET_DIR" tmux -L trunctest kill-server 2>/dev/null || true
    rm -rf "$SOCKET_DIR"
}
trap cleanup EXIT

export TMUX_TMPDIR="$SOCKET_DIR"
export TMPDIR="${TMPDIR:-/tmp}"
export TERM=xterm-256color
export TMUX="$SOCKET_DIR/tmux-$(id -u)/trunctest"

tmux -L trunctest new-session -d -s test -n strdl-nvim 'sleep 60'
for name in mermaid.nvim strudel-mcp strudel-atlas tree-sitter-strdl tree-sitter-strdl; do
    tmux -L trunctest new-window -d -t test -n "$name" 'sleep 60'
done

python3 - "$SOCKET_DIR" "$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)" <<'PY'
import fcntl, os, pty, select, signal, struct, subprocess, sys, termios, time, tomllib
from pathlib import Path

sock, root = sys.argv[1], Path(sys.argv[2]).resolve()
palette = tomllib.loads((root / 'colors/zedro-dracula.toml').read_text())
# Ellipsis and alert glyphs are user-customizable via zd-ui.
sys.path.insert(0, str(root / 'scripts/zd-ui'))
import importlib.util
spec = importlib.util.spec_from_file_location('zdui', root / 'scripts/zd-ui/zd-ui.py')
zdui = importlib.util.module_from_spec(spec)
sys.modules['zdui'] = zdui
spec.loader.exec_module(zdui)
cat = zdui.load_catalogs()
ELLIPSIS = zdui.detect_option(zdui.OPTION_BY_NAME['tmux-tab-ellipsis'], cat)[0]['value']
BANG_GLYPH = zdui.detect_option(zdui.OPTION_BY_NAME['tmux-alerts'], cat)[0]['bang']
GREEN = palette['base']['green']
CYAN = palette['base']['cyan']
YELLOW = palette['base']['yellow']
r, g, b = (int(YELLOW[i:i + 2], 16) for i in (1, 3, 5))
YELLOW_BG = f'\x1b[48;2;{r};{g};{b}m'.encode()
# 256-color clients emit the nearest xterm cube entry instead of RGB escapes.
levels = (0, 95, 135, 175, 215, 255)
cube = [min(range(6), key=lambda i: abs(levels[i] - c)) for c in (r, g, b)]
YELLOW_256_BG = f'\x1b[48;5;{16 + 36 * cube[0] + 6 * cube[1] + cube[2]}m'.encode()
env = dict(os.environ, TMUX_TMPDIR=sock, TERM='xterm-256color')
attach_env = dict(env)
attach_env.pop('TMUX', None)
pid, fd = pty.fork()
if pid == 0:
    os.execvpe('tmux', ['tmux', '-L', 'trunctest', 'attach', '-t', 'test'], attach_env)
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack('HHHH', 50, 186, 0, 0))

failures = 0

def sh(*args):
    return subprocess.check_output(['tmux', '-L', 'trunctest', *args], env=env, text=True).strip()

def label(window):
    return sh('display-message', '-p', '-t', f'test:{window}', '#{T:window-status-format}')

def current(window):
    return sh('display-message', '-p', '-t', f'test:{window}', '#{T:window-status-current-format}')

def check(name, ok, detail=''):
    global failures
    if ok:
        print(f'PASS {name}')
    else:
        print(f'FAIL {name}: {detail}', file=sys.stderr)
        failures += 1

try:
    time.sleep(0.7)
    sh('select-window', '-t', 'test:5')  # long active name
    time.sleep(0.3)
    long_active = label(2)
    check('inactive name truncated with ellipsis', ELLIPSIS in long_active, long_active)
    check('active tab keeps full name',
          'tree-sitter-strdl' in current(5), current(5))

    sh('select-window', '-t', 'test:1')  # short active name
    time.sleep(0.3)
    short_active = label(2)
    check('active tab full with short name',
          'strdl-nvim' in current(1), current(1))
    check('inactive tabs get more room when active name is short',
          len(short_active) > len(long_active),
          f'long={long_active} short={short_active}')

    # Alert markers (current zd-ui glyphs) add columns; the budget must shrink
    # inactive names so the right status section still fits.
    no_alerts = label(2)
    for w in (2, 3, 4, 6):
        sh('set-option', '-w', '-t', f'test:{w}', '@job_done', GREEN if w % 2 else CYAN)
    time.sleep(0.3)
    with_alerts = label(2)
    import re
    plain = lambda s: re.sub(r'#\[[^\]]*\]', '', s)
    check('alert markers shrink inactive names',
          f'{BANG_GLYPH} ' in with_alerts and len(plain(with_alerts)) <= len(plain(no_alerts)),
          f'no_alerts={plain(no_alerts)} with_alerts={plain(with_alerts)}')

    # Select the longest-named tab while all tabs carry alert markers: expanding
    # the active name must still leave the right status section uncovered.
    for w in range(1, 7):
        sh('set-option', '-w', '-t', f'test:{w}', '@job_done', GREEN if w % 2 else CYAN)
    sh('select-window', '-t', 'test:5')
    time.sleep(0.3)
    out = b''
    deadline = time.time() + 0.5
    while time.time() < deadline and select.select([fd], [], [], 0.05)[0]:
        try:
            out += os.read(fd, 65536)
        except OSError:
            break
    check('right status section follows last tab cleanly with alerts and long active name',
          b'1:' in out and b'6:' in out and b'zedro' in out
          and (YELLOW_BG in out or YELLOW_256_BG in out),
          'status sections missing or clipped')

    # Non-default status-right-style disables tmux's right-alignment padding and
    # leaves the right section stranded after the last window tab.
    style = sh('show-options', '-gv', 'status-right-style')
    check('status-right-style stays default for right alignment', style == 'default', style)

    # Replay a status-line redraw and confirm the last visible character of the
    # right section reaches the terminal's right edge (186 columns), rather
    # than ending early with invisible black padding after it.
    status = ''
    for m in re.finditer(r'\x1b\[H(.*?)\x1b\[\?12l', out.decode('utf8', 'replace'), re.S):
        if 'zedro' in m.group(1):
            status = m.group(1)
    x = 0
    last_visible = 0
    for m in re.finditer(r'\x1b\[\??[0-9;]*[A-Za-z]|\x1b\([A-Za-z0-9]|.', status, re.S):
        seq = m.group(0)
        if seq == '\x1b[H':
            x = 0
        elif (c := re.fullmatch(r'\x1b\[([0-9]*)C', seq)):
            x += int(c.group(1) or 1)
        elif not seq.startswith('\x1b'):
            x += 1
            if seq.strip():
                last_visible = x
    check('right status section is flush with the right edge',
          last_visible >= 185,
          f'right section ends at column {last_visible}, expected >= 185')
finally:
    os.kill(pid, signal.SIGKILL)
    os.waitpid(pid, 0)

sys.exit(failures)
PY
