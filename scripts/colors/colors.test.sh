#!/usr/bin/env bash
# Regression checks for the global Zedro Dracula palette and its consumers.
# Every color literal in active configs must come from colors/zedro-dracula.toml,
# and every generated file must match the output of scripts/colors/generate.py.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

pass() { printf 'PASS %s\n' "$*"; }
skip() { printf 'SKIP %s\n' "$*"; }
fail() { printf 'FAIL %s\n' "$*" >&2; exit 1; }
have() { command -v "$1" >/dev/null 2>&1; }

# 1. Generated files must be in sync with the TOML palette.
python3 scripts/colors/generate.py --check >/dev/null || fail 'generated color configs have drifted'
pass 'generated configs match colors/zedro-dracula.toml'

# 2. Palette completeness and hex validity.
python3 - <<'PY' || fail 'palette validation failed'
import re, tomllib
from pathlib import Path
p = tomllib.loads(Path('colors/zedro-dracula.toml').read_text())
required = {
    'base': {'bg', 'fg', 'selection', 'comment', 'red', 'orange', 'yellow',
             'green', 'purple', 'cyan', 'pink', 'bright_red', 'bright_green',
             'bright_yellow', 'bright_blue', 'bright_magenta', 'bright_cyan',
             'bright_white', 'menu', 'visual', 'gutter_fg', 'nontext',
             'white', 'black'},
    'accent': {'surface', 'surface_alt', 'green', 'green_search', 'purple',
               'purple_soft', 'yellow', 'yellow_alt', 'selection', 'cursor',
               'tab_active_bg', 'tab_inactive_bg'},
    'ansi': {'black', 'red', 'green', 'yellow', 'blue', 'magenta', 'cyan',
             'white', 'bright_black', 'bright_red', 'bright_green',
             'bright_yellow', 'bright_blue', 'bright_magenta', 'bright_cyan',
             'bright_white'},
}
hex_re = re.compile(r'#[0-9A-F]{6}\Z')
for group, names in required.items():
    assert set(p[group]) == names, f'unexpected keys in [{group}]'
    for name, value in p[group].items():
        assert hex_re.fullmatch(value), f'invalid color {group}.{name}={value!r}'
print('palette tokens valid')
PY
pass 'palette TOML has the complete Dracula + accent + ANSI 16 set'

# 3. Every active config's hex colors belong to the palette.
python3 - <<'PY' || fail 'off-palette color literal found'
import re, tomllib, sys
from pathlib import Path
p = tomllib.loads(Path('colors/zedro-dracula.toml').read_text())
allowed = {v.upper() for group in p.values() for v in group.values()}
files = [
    'starship.toml', 'kitty/kitty.conf', 'kitty/dracula.conf', 'kitty/diff.conf',
    'ghostty/config', 'hypr/hyprland.conf', 'hypr/colors/dracula.conf',
    'waybar/style.css', 'eww/eww.scss', 'zed/themes/dracula.json',
    'btop/themes/zedro-dracula.theme', 'fuzzel.ini', 'fuzzel/fuzzel.ini',
    'fzf/fzf.conf', 'scripts/tmux/choose-project.sh', 'scripts/colors.sh',
    'omarchy/zedro-dracula/colors.toml', 'rex/zedro-dracula.conf',
]
hex_re = re.compile(r'#([0-9A-Fa-f]{6})([0-9A-Fa-f]{2})?(?!\w)')
bare_re = re.compile(r'(?<![A-Za-z0-9_#])[0-9A-Fa-f]{8}(?![A-Za-z0-9_])')
rgba_re = re.compile(r'rgba\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*,')
allowed_rgb = {
    tuple(int(v[i:i + 2], 16) for i in (1, 3, 5)) for v in allowed
}
bad = []
for rel in files:
    for lineno, line in enumerate(Path(rel).read_text().splitlines(), 1):
        s = line.strip()
        if s.startswith(('#', '//', ';')):
            continue
        for m in hex_re.finditer(line):
            color = '#' + m.group(1).upper()
            if color not in allowed:
                bad.append(f'{rel}:{lineno} {m.group(0)} (expected one of {sorted(allowed)})')
        # Formats whose hex literals must carry a leading '#'.
        if rel.startswith(('fuzzel', 'waybar/', 'zed/')):
            for m in bare_re.finditer(line):
                bad.append(f'{rel}:{lineno} missing # on {m.group(0)}')
        # CSS rgba() needs comma-separated numeric RGB channels from the palette.
        if rel.endswith('.css') and 'rgba(' in line:
            matches = list(rgba_re.finditer(line))
            if not matches:
                bad.append(f'{rel}:{lineno} invalid rgba() syntax: {s}')
            for m in matches:
                if tuple(int(x) for x in m.groups()) not in allowed_rgb:
                    bad.append(f'{rel}:{lineno} off-palette rgba({",".join(m.groups())})')
if bad:
    print('\n'.join(bad[:20]), file=sys.stderr)
    sys.exit(1)
print(f'{len(files)} active configs use only palette colors')
PY
pass 'active configs contain only palette hex colors'

# 4. Shell palette: valid bash, exported hex tokens, truecolor legacy variables.
bash -n scripts/colors.sh || fail 'scripts/colors.sh is not valid bash'
SHELL_CHECK="$(bash -c 'source scripts/colors.sh; printf "%s|%s|%s|%s" "$ZD_BG" "$ZD_ACCENT_SURFACE" "$PRP" "$ZD_GREEN"')" || fail 'sourcing scripts/colors.sh failed'
[[ "$SHELL_CHECK" == '#282A36|#000000|'"$(printf '\033[38;2;132;38;255m')"'|#34EB43' ]] \
  || fail "shell palette mismatch: $SHELL_CHECK"
pass 'scripts/colors.sh exports palette hex and Dracula ANSI variables'

# 5. Node ANSI helpers match the palette ANSI map.
if have node; then
  node --check scripts/opencode/wizard-colors.mjs || fail 'wizard-colors.mjs syntax error'
  FORCE_COLOR=1 NO_COLOR= node --input-type=module -e '
import { red, green, yellow, blue, magenta, cyan } from "./scripts/opencode/wizard-colors.mjs";
const expected = [
  [red("x"), "\u001b[38;2;255;85;85mx\u001b[0m"],
  [green("x"), "\u001b[38;2;80;250;123mx\u001b[0m"],
  [yellow("x"), "\u001b[38;2;241;250;140mx\u001b[0m"],
  [blue("x"), "\u001b[38;2;189;147;249mx\u001b[0m"],
  [magenta("x"), "\u001b[38;2;255;121;198mx\u001b[0m"],
  [cyan("x"), "\u001b[38;2;139;233;253mx\u001b[0m"],
];
for (const [actual, want] of expected) {
  if (actual !== want) throw new Error(`${actual} != ${want}`);
}
' || fail 'wizard-colors.mjs ANSI codes do not match the palette'
  pass 'OpenCode ANSI helpers match the palette ANSI map'
else
  skip 'node unavailable; skipped OpenCode ANSI helper check'
fi

# 6. Neovim palette module loads and Dracula plugin has no raw hex colors.
if have nvim; then
  nvim --headless -u NONE -c 'lua local p = require("zedro.palette"); assert(p.base.bg == "#282A36" and p.accent.surface == "#000000" and p.ansi.blue == "#BD93F9")' -c 'qa!' \
    >/dev/null 2>&1 || fail 'nvim/lua/zedro/palette.lua failed to load'
  pass 'Neovim loads generated palette'
else
  skip 'nvim unavailable; skipped Neovim palette load check'
fi
! grep -qE '#[0-9a-fA-F]{6}' nvim/lua/zedro/plugins/ui/dracula.lua \
  || fail 'dracula.lua contains raw hex colors instead of palette tokens'
pass 'dracula.lua uses palette tokens instead of raw hex'

# 7. Zed theme is valid JSON.
python3 -m json.tool zed/themes/dracula.json >/dev/null || fail 'zed/themes/dracula.json is invalid JSON'
pass 'Zed theme JSON is valid'

# 8. Kitty resolves the canonical ANSI 16 colors.
if have kitty; then
  KITTY_CONFIG_DIRECTORY="$ROOT/kitty" kitty +runpy '
import tomllib
from kitty.config import load_config
p = tomllib.loads(open("colors/zedro-dracula.toml").read())
o = load_config("kitty/kitty.conf")
ansi = ["black","red","green","yellow","blue","magenta","cyan","white",
        "bright_black","bright_red","bright_green","bright_yellow",
        "bright_blue","bright_magenta","bright_cyan","bright_white"]
for i, name in enumerate(ansi):
    got = getattr(o, f"color{i}")
    want = p["ansi"][name].lstrip("#")
    assert got.as_hex.lower() == want.lower(), f"color{i}: {got} != {want}"
assert o.foreground.as_hex.lower() == p["base"]["fg"].lstrip("#").lower()
assert o.background.as_hex.lower() == p["accent"]["surface"].lstrip("#").lower()
assert o.cursor.as_hex.lower() == p["accent"]["cursor"].lstrip("#").lower()
' >/dev/null 2>&1 || fail 'kitty config does not resolve to the palette'
  pass 'kitty resolves the canonical ANSI 16 colors and surfaces'
else
  skip 'kitty unavailable; skipped kitty resolution check'
fi

# 9. Ghostty resolves the canonical palette in an isolated config home.
if have ghostty; then
  GHOSTTY_TMP="$(mktemp -d "${TMPDIR:-/tmp}/opencode/ghostty.XXXXXX")"
  trap 'rm -rf "${GHOSTTY_TMP:-}" "${TMUX_TMP:-}"' EXIT
  mkdir -p "$GHOSTTY_TMP/ghostty"
  cp ghostty/config "$GHOSTTY_TMP/ghostty/config"
  XDG_CONFIG_HOME="$GHOSTTY_TMP" ghostty +show-config --no-pager > "$GHOSTTY_TMP/resolved" 2>&1 \
    || fail 'ghostty failed to parse ghostty/config'
  python3 - "$GHOSTTY_TMP/resolved" <<'PY' || fail 'ghostty palette does not match the TOML'
import sys, tomllib
from pathlib import Path
p = tomllib.loads(Path('colors/zedro-dracula.toml').read_text())
text = Path(sys.argv[1]).read_text().lower()
for i, name in enumerate(["black","red","green","yellow","blue","magenta","cyan","white",
                          "bright_black","bright_red","bright_green","bright_yellow",
                          "bright_blue","bright_magenta","bright_cyan","bright_white"]):
    want = f"palette = {i}={p['ansi'][name].lower()}"
    assert want in text, f"missing {want}"
assert f"cursor-color = {p['accent']['cursor'].lower()}" in text
PY
  pass 'ghostty resolves the canonical ANSI 16 colors'
else
  skip 'ghostty unavailable; skipped ghostty resolution check'
fi

# 10. tmux uses generated global palette variables inside .tmux.conf itself.
python3 - <<'PY' || fail '.tmux.conf contains hardcoded colors outside the generated block'
import re, sys
from pathlib import Path
text = Path('.tmux.conf').read_text()
begin = '# >>> generated palette (scripts/colors/generate.py, colors/zedro-dracula.toml) >>>'
end = '# <<< end generated palette <<<'
assert begin in text and end in text, 'missing generated palette markers'
variables = text[text.index(begin):text.index(end) + len(end)]
assert re.search(r"^zd_surface='#000000'$", variables, re.M), 'missing zd_surface variable'
assert '${zd_surface}' in text, 'tmux.conf does not use palette variables'
outside = text.replace(variables, '')
bad = re.findall(r'(?:bg|fg)=#[0-9A-Fa-f]{6}', outside)
if bad:
    print('hardcoded colors:', bad, file=sys.stderr)
    sys.exit(1)
print('tmux.conf uses only generated palette variables')
PY
if have tmux; then
  # isolated server path stays short even when TMPDIR is deep (e.g. CI/pty).
  TMUX_TEST_TMP="/tmp"
  [[ -w "$TMUX_TEST_TMP" ]] || TMUX_TEST_TMP="${TMPDIR:-/tmp}"
  TMUX_TMP="$(mktemp -d "$TMUX_TEST_TMP/opcolors.XXXXXX")"
  trap 'rm -rf "${GHOSTTY_TMP:-}" "${TMUX_TMP:-}"' EXIT
  TMUX_TMPDIR="$TMUX_TMP" tmux -L colorchk -f "$ROOT/.tmux.conf" new-session -d -s probe 'sleep 10' \
    >/dev/null 2>&1 || fail 'tmux failed to load .tmux.conf'
  TMUX_STYLE="$(TMUX_TMPDIR="$TMUX_TMP" tmux -L colorchk show-options -g status-style)"
  TMUX_LEFT="$(TMUX_TMPDIR="$TMUX_TMP" tmux -L colorchk show-options -g status-left)"
  TMUX_TMPDIR="$TMUX_TMP" tmux -L colorchk kill-server >/dev/null 2>&1 || true
  [[ "$TMUX_STYLE" == *'bg=#000000,fg=#F8F8F2'* ]] || fail "tmux status-style mismatch: $TMUX_STYLE"
  [[ "$TMUX_LEFT" != *'${zd_'* ]] || fail "tmux status-left has unexpanded variables: $TMUX_LEFT"
  pass 'tmux loads .tmux.conf with expanded global palette variables'
else
  skip 'tmux unavailable; skipped tmux load check'
fi

# 11. Starship parses its Dracula hex styles.
if have starship; then
  TERM=xterm-256color STARSHIP_CONFIG="$ROOT/starship.toml" starship print-config >/dev/null \
    || fail 'starship.toml is invalid'
  pass 'starship.toml parses with palette hex styles'
else
  skip 'starship unavailable; skipped starship parse check'
fi

# 12. fzf parses the generated Zedro palette and both installers link it.
if have fzf; then
  FZF_DEFAULT_OPTS_FILE="$ROOT/fzf/fzf.conf" fzf --filter=zedro <<< $'zedro\ndracula' \
    >/dev/null 2>&1 || fail 'fzf rejected fzf/fzf.conf'
else
  skip 'fzf unavailable; skipped fzf parse check'
fi
python3 - <<'PY' || fail 'fzf/fzf.conf does not use Zedro accents'
from pathlib import Path
line = next(l for l in Path('fzf/fzf.conf').read_text().splitlines() if l.startswith('--color='))
for token in ('bg:#000000', 'bg+:#674B94', 'hl+:#34EB43', 'prompt:#E8EB34',
              'pointer:#34EB43', 'border:#8426FF', 'preview-bg:#000001'):
    assert token in line, f'missing Zedro accent {token}'
assert 'bg:#282A36' not in line, 'vanilla Dracula background found'
PY
grep -q 'export FZF_DEFAULT_OPTS_FILE="\$XDG_CONFIG_HOME/fzf/fzf.conf"' .zshenv \
  || fail '.zshenv does not export FZF_DEFAULT_OPTS_FILE'
grep -q 'FZF_DEFAULT_OPTS_FILE' scripts/tmux/choose-project.sh \
  || fail 'choose-project.sh does not use the generated fzf palette'
! grep -q 'DRACULA_COLORS\|--color=' scripts/tmux/choose-project.sh \
  || fail 'choose-project.sh overrides the global fzf palette'
grep -q '\["\$HOME/.dotfiles/fzf"\]="\$HOME/.config/fzf"' scripts/arch/sym.sh \
  || fail 'scripts/arch/sym.sh is missing the fzf symlink'
grep -q ' fzf ' scripts/setup.sh \
  || fail 'scripts/setup.sh is missing fzf from XDG configs'
pass 'fzf loads the generated Zedro palette and both installers symlink it'

# 13. Omarchy theme resolves to the Zedro ANSI map and both installers link it.
if command -v omarchy-theme-color >/dev/null 2>&1; then
  python3 - <<'PY' || fail 'Omarchy colors.toml does not resolve to the Zedro palette'
import subprocess, tomllib
from pathlib import Path
p = tomllib.loads(Path('colors/zedro-dracula.toml').read_text())
resolved = dict(
    line.split('\t', 1)
    for line in subprocess.check_output(
        ['omarchy-theme-color', '--file', 'omarchy/zedro-dracula/colors.toml', '--all'],
        text=True,
    ).splitlines()
)
expected = {
    'accent': p['accent']['green'],
    'selection': p['accent']['selection'],
    'background': p['accent']['surface'],
    'foreground': p['base']['fg'],
    'color0': p['accent']['surface'],
    'color1': p['ansi']['red'],
    'color2': p['ansi']['green'],
    'color3': p['ansi']['yellow'],
    'color4': p['ansi']['blue'],
    'color5': p['ansi']['magenta'],
    'color6': p['ansi']['cyan'],
    'color7': p['ansi']['white'],
    'color8': p['ansi']['bright_black'],
    'color9': p['ansi']['bright_red'],
    'color10': p['ansi']['bright_green'],
    'color11': p['ansi']['bright_yellow'],
    'color12': p['ansi']['bright_blue'],
    'color13': p['ansi']['bright_magenta'],
    'color14': p['ansi']['bright_cyan'],
    'color15': p['ansi']['bright_white'],
}
for key, want in expected.items():
    got = resolved.get(key, '').upper()
    assert got == want.upper(), f'{key}: {got} != {want}'
assert resolved['hyprland_active_border'] == 'green purple 45deg'
print('Omarchy resolves the Zedro semantic and ANSI 16 palette')
PY
else
  skip 'omarchy-theme-color unavailable; skipped Omarchy palette resolution check'
fi
grep -q 'link "\$DOTFILES/omarchy/zedro-dracula" "\${XDG_CONFIG_HOME:-\$HOME/.config}/omarchy/themes/zedro-dracula"' scripts/setup.sh \
  || fail 'scripts/setup.sh does not link the Omarchy Zedro theme'
grep -q '\["\$HOME/.dotfiles/omarchy/zedro-dracula/"\]="\$HOME/.config/omarchy/themes/zedro-dracula"' scripts/arch/sym.sh \
  || fail 'scripts/arch/sym.sh does not link the Omarchy Zedro theme'
pass 'both installers symlink the generated Omarchy Zedro theme'

# 14. OpenCode generated theme and its override layer.
python3 - <<'PY' || fail 'OpenCode generated theme or override layer is invalid'
import json, sys
from pathlib import Path
sys.path.insert(0, 'scripts/colors')
import generate, opencode_theme as ot

flat = generate.load_palette(generate.PALETTE_FILE)
overrides = ot.parse_overrides(ot.OVERRIDES_FILE)
theme = json.loads(Path('opencode/themes/zedro-dracula.json').read_text())
assert theme == ot.build(flat, overrides), 'generated theme drifted from builder'
assert theme['$schema'] == 'https://opencode.ai/theme.json'
base, hue = theme['base'], theme['dark']['hue']
assert base['categorical'], 'missing categorical hues'
for name in ot.HUES:
    assert set(hue[name]) == set(ot.STEPS), f'incomplete hue {name}'
for alias in ('accent', 'interactive', 'neutral'):
    assert hue[alias].startswith('$hue.'), f'missing hue alias {alias}'
derived = ot.derive_system(flat)
assert base['background']['base'] == derived['bg']
assert base['text']['base'] == derived['fg']
assert base['syntax']['keyword'] == derived['syntax_keyword']
assert ot.build(flat, {'text.base': 'accent.green'})['base']['text']['base'] == flat['accent.green']
for bad in ({'text.base': '#123456'}, {'text.unknown': 'base.fg'}, {'unknown.base': 'base.fg'}):
    try:
        ot.build(flat, bad)
    except SystemExit:
        continue
    raise AssertionError(f'accepted invalid override {bad}')
setup = Path('scripts/setup.sh').read_text()
sym = Path('scripts/arch/sym.sh').read_text()
assert 'for name in AGENTS.md opencode.json cli.json agents commands skills themes; do' in setup
assert '["$HOME/.dotfiles/opencode/cli.json"]="${XDG_CONFIG_HOME:-$HOME/.config}/opencode/cli.json"' in sym
assert '["$HOME/.dotfiles/opencode/themes/"]="${XDG_CONFIG_HOME:-$HOME/.config}/opencode/themes"' in sym
print('OpenCode theme V2 shape, fail-closed overrides, and installers passed')
PY
pass 'OpenCode generated theme matches V2 schema, validates overrides, and is linked'

# 15. Omarchy generated theme override layer.
python3 - <<'PY' || fail 'Omarchy theme override layer is invalid'
import shutil, subprocess, sys, tempfile
from pathlib import Path
sys.path.insert(0, 'scripts/colors')
import generate, omarchy_theme as ot

flat = generate.load_palette(generate.PALETTE_FILE)
overrides = ot.parse_overrides(ot.OVERRIDES_FILE)
assert Path('omarchy/zedro-dracula/colors.toml').read_text() == ot.render(flat), \
    'generated Omarchy theme drifted from builder'
probe = ot.build(flat, {
    'color4': 'accent.purple',
    'bright_foreground': 'accent.yellow',
    'hyprland_active_border': 'purple green 45deg',
})
assert probe['color4'] == flat['accent.purple']
assert probe['bright_foreground'] == flat['accent.yellow']
for bad in (
    {'unknown_key': 'base.fg'},
    {'accent': '#123456'},
    {'cursor': 'accent.green'},
    {'color0': 'base.bg'},
    {'color7': 'base.fg'},
    {'hyprland_active_border': '$(touch /tmp/pwn)'},
):
    try:
        ot.build(flat, bad)
    except SystemExit:
        continue
    raise AssertionError(f'accepted invalid override {bad}')
if shutil.which('omarchy-theme-color'):
    with tempfile.TemporaryDirectory(prefix='omarchy-theme-', dir='/tmp/opencode') as tmp:
        path = Path(tmp) / 'colors.toml'
        path.write_text(ot.format_colors(probe), encoding='utf-8')
        resolved = dict(
            line.split('\t', 1)
            for line in subprocess.check_output(
                ['omarchy-theme-color', '--file', str(path), '--all'], text=True,
            ).splitlines()
        )
        assert resolved['color4'] == flat['accent.purple']
        assert resolved['cursor'] == flat['accent.yellow'], 'cursor must follow bright_foreground'
        assert resolved['hyprland_active_border'] == 'purple green 45deg'
print('Omarchy override resolution and fail-closed validation passed')
PY
pass 'Omarchy generated theme validates overrides and resolves through omarchy-theme-color'

# 16. Rex generated Ghostty-format theme and config wiring.
python3 - <<'PY' || fail 'rex/zedro-dracula.conf does not match the canonical palette'
import tomllib
from pathlib import Path
p = tomllib.loads(Path('colors/zedro-dracula.toml').read_text())
text = Path('rex/zedro-dracula.conf').read_text()
assert f'background = {p["accent"]["surface"]}' in text
assert f'foreground = {p["base"]["fg"]}' in text
assert f'cursor-color = {p["accent"]["cursor"]}' in text
assert f'selection-background = {p["base"]["selection"]}' in text
for i, name in enumerate(["black", "red", "green", "yellow", "blue",
                          "magenta", "cyan", "white", "bright_black",
                          "bright_red", "bright_green", "bright_yellow",
                          "bright_blue", "bright_magenta", "bright_cyan",
                          "bright_white"]):
    assert f'palette = {i}={p["ansi"][name]}' in text, f'missing palette {i}'
print('Rex theme matches the canonical ANSI 16 palette and surfaces')
PY
pass 'Rex theme matches the canonical Zedro Dracula palette'
if have luac; then
  luac -p rex/init.lua || fail 'rex/init.lua has a Lua syntax error'
  pass 'rex/init.lua parses as Lua'
else
  skip 'luac unavailable; skipped Rex init.lua syntax check'
fi
grep -q 'link "\$DOTFILES/rex/init.lua" "\$REX/init.lua"' scripts/setup.sh \
  || fail 'scripts/setup.sh does not link rex/init.lua'
grep -q 'link "\$DOTFILES/rex/zedro-dracula.conf" "\$REX/zedro-dracula.conf"' scripts/setup.sh \
  || fail 'scripts/setup.sh does not link the generated Rex theme'
pass 'Rex config and generated theme are wired into scripts/setup.sh'

printf '%s\n' 'all color checks passed'
