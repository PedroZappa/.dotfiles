#!/usr/bin/env bash
# Regression checks for zd-ui (status-bar icons, separators, tmux presentation).
# All apply tests run on a disposable copy of the config files.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES="$(cd "$SCRIPT_DIR/../.." && pwd)"

python3 - "$DOTFILES" "$SCRIPT_DIR" <<'PY'
import importlib.util
import json
import os
import pty
import re
import select
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

dotfiles, script_dir = map(Path, sys.argv[1:3])
spec = importlib.util.spec_from_file_location("zdui", script_dir / "zd-ui.py")
ui = importlib.util.module_from_spec(spec)
sys.modules["zdui"] = ui
spec.loader.exec_module(ui)


def check(label, cond):
    if not cond:
        raise AssertionError(label)
    print(f"PASS {label}")


cat = ui.load_catalogs()
pairs, glyphs, choices = cat["pairs"]["pairs"], cat["glyphs"]["glyphs"], cat["choices"]
check("catalogs contain pairs, glyphs, and value choices", len(pairs) >= 20 and len(glyphs) >= 50 and len(choices) >= 7)
check("pair ids are unique", len({p["id"] for p in pairs}) == len(pairs))
check("glyph ids are unique", len({g["id"] for g in glyphs}) == len(glyphs))
font_path = os.environ.get("ZD_UI_FONT")
if not font_path and shutil.which("fc-match"):
    candidate = subprocess.run(
        ["fc-match", "-f", "%{file}", "Symbols Nerd Font"],
        capture_output=True, text=True, check=False,
    ).stdout.strip()
    if candidate and Path(candidate).is_file():
        font_path = candidate
cmap = None
if font_path and Path(font_path).is_file():
    try:
        cmap = __import__("fontTools.ttLib", fromlist=["TTFont"]).TTFont(font_path).getBestCmap()
    except ImportError:
        cmap = None
if cmap is not None:
    check("all catalog glyphs exist in installed Nerd Font (or are standard Unicode)", all(
        int(code, 16) in cmap
        for p in pairs for code in (p["open"], p["close"])
    ) and all(int(g["code"], 16) in cmap for g in glyphs if g.get("code") and int(g["code"], 16) >= 0xE000))
else:
    print("SKIP Nerd Font glyph coverage (font or fontTools unavailable; set ZD_UI_FONT)")
glyph_groups = {g["group"] for g in glyphs}
none_choices = [g for g in glyphs if g["name"] == "none"]
check("every glyph group has a no-glyph choice", {g["group"] for g in none_choices} == glyph_groups
      and all(g["code"] == "" and g["char"] == "" for g in none_choices))
check("all 18 options defined with unique names", len(ui.OPTIONS) == 18 and len(ui.OPTION_BY_NAME) == 18)
assert ui.parse_expect("ctrl-b\nflame-thick\n") == ("ctrl-b", ["flame-thick"])
assert ui.parse_expect("ctrl-r\ntmux-windows\n") == ("ctrl-r", ["tmux-windows"])
assert ui.parse_expect("ctrl-g\n") == ("ctrl-g", [])
assert ui.parse_expect("\nflame-thick\n") == ("", ["flame-thick"])
assert ui.parse_expect("tmux-windows\n") == ("", ["tmux-windows"])
check("parse_expect handles fzf --expect sentinel and stub output", True)
staged_probe = {"tmux-status-position": ui.find_choice(ui.OPTION_BY_NAME["tmux-status-position"], "bottom", cat)}
assert json.loads(ui.fzf_env(staged_probe)[ui.STAGED_ENV]) == {"tmux-status-position": "bottom"}
os.environ[ui.STAGED_ENV] = json.dumps({"tmux-status-position": "bottom"})
try:
    assert ui.staged_from_env(cat)["tmux-status-position"]["id"] == "bottom"
finally:
    del os.environ[ui.STAGED_ENV]
os.environ[ui.STAGED_ENV] = "invalid"
try:
    assert ui.staged_from_env(cat) == {}
finally:
    del os.environ[ui.STAGED_ENV]
check("staged choice payload serializes and resolves safely", True)
os.environ[ui.STAGED_ENV] = json.dumps({"tmux-status-position": "bottom"})
try:
    assert ui.STAGED_ENV not in ui.fzf_env({})
finally:
    del os.environ[ui.STAGED_ENV]
os.environ[ui.STAGED_ENV] = json.dumps({"unknown": "bottom", "tmux-status-position": "nope", "yazi": 7})
try:
    assert ui.staged_from_env(cat) == {}
finally:
    del os.environ[ui.STAGED_ENV]
assert "make zd-ui --" not in ui.CONTROLS_TEXT
check("staged env clears inheritance, ignores invalid ids, and controls use ARGS", True)

# Real fzf smoke test: verify --expect and --multi keys against a pty.
if shutil.which("fzf"):
    def pty_fzf(args, keys):
        master, slave = pty.openpty()
        env = {**os.environ, "FZF_DEFAULT_OPTS": "", "TERM": "xterm-256color", "NO_COLOR": "1"}
        env.pop("FZF_DEFAULT_OPTS_FILE", None)
        proc = subprocess.Popen(
            ["fzf", *args], stdin=subprocess.PIPE, stdout=subprocess.PIPE,
            stderr=slave, env=env,
        )
        os.close(slave)
        proc.stdin.write(b"one\ntwo\n")
        proc.stdin.close()
        buf, deadline = b"", time.time() + 5
        while time.time() < deadline and b"one" not in buf:
            ready, _, _ = select.select([master], [], [], 0.1)
            if ready:
                buf += os.read(master, 65536)
        for key in keys:
            os.write(master, key)
            time.sleep(0.08)
        try:
            out, _ = proc.communicate(timeout=5)
        except subprocess.TimeoutExpired:
            proc.kill()
            out, _ = proc.communicate()
        os.close(master)
        return proc.returncode, out.decode("utf-8", "replace")

    rc, out = pty_fzf(["--expect=ctrl-b,ctrl-r,ctrl-g"], [b"\x02"])
    assert rc == 0 and out.splitlines()[0] == "ctrl-b", (rc, out)
    rc, out = pty_fzf(
        ["--multi", "--bind=ctrl-a:select-all,ctrl-x:deselect-all"], [b"\x01", b"\r"],
    )
    assert rc == 0 and out.splitlines() == ["one", "two"], (rc, out)
    check("real fzf pty smoke test covers --expect and --multi select-all", True)
else:
    print("SKIP real fzf pty smoke test (fzf unavailable)")
check("window tabs grouped and pane pad slot present", (
    ui.EXPECTED_SLOTS["tmux-windows"] == 4
    and ui.EXPECTED_SLOTS["tmux-panes"] == 3
    and "tmux-windows-inactive" not in ui.OPTION_BY_NAME
    and "tmux-windows-active" not in ui.OPTION_BY_NAME
))
check("decorative pairs request extra pane padding", (
    ui.find_choice(ui.OPTION_BY_NAME["tmux-panes"], "flame-thick", cat)["pane_pad"] == 1
    and ui.find_choice(ui.OPTION_BY_NAME["tmux-panes"], "rounded", cat)["pane_pad"] == 0
))

for option in ui.OPTIONS:
    slots = ui.slots_in_text(ui.read_option(option), option)
    check(f"{option.name}: {ui.EXPECTED_SLOTS[option.name]} slots", len(slots) == ui.EXPECTED_SLOTS[option.name])
current = ui.detect_all(cat)
check("every option detects a catalog choice on host config", all(current.values()))

colors = ui.load_config_colors()
check("preview colors come from dotfiles config", (
    colors["purple"] == "#8426FF" and colors["yellow"] == "#F1FA8C"
    and colors["surface"] == "#000000" and colors["yazi_mode"] == "#0000FF"
))

# Round-trip: render every choice of every option and detect it back.
for option in ui.OPTIONS:
    text = ui.read_option(option)
    for choice in ui.catalog_choices(option, cat):
        rendered = ui.render_option(text, option, ui.choice_values(choice, option))
        vals = {r: g for _, _, g, r in ui.slots_in_text(rendered, option)}
        assert all(vals.get(r) == v for r, v in ui.choice_values(choice, option).items()), (option.name, choice["id"])
        assert "\x1b[38;2;" in ui.render_option_preview(option, choice, colors, cat)
check("all choices round-trip through render_option and preview cleanly", True)

# Mixed tmux options (different caps for inactive/active/panes + glyph + layout) compose cleanly.
mix = [
    (ui.OPTION_BY_NAME["tmux-windows"], ui.find_choice(ui.OPTION_BY_NAME["tmux-windows"], "flame-thick", cat)),
    (ui.OPTION_BY_NAME["tmux-panes"], ui.find_choice(ui.OPTION_BY_NAME["tmux-panes"], "rounded", cat)),
    (ui.OPTION_BY_NAME["tmux-window-sep-glyph"], ui.find_choice(ui.OPTION_BY_NAME["tmux-window-sep-glyph"], "separator-276f", cat)),
    (ui.OPTION_BY_NAME["tmux-status-position"], ui.find_choice(ui.OPTION_BY_NAME["tmux-status-position"], "bottom", cat)),
]
plan = ui.plan_selections(mix, cat)
assert list(plan) == [".tmux.conf"]
mixed_text = plan[".tmux.conf"][1]
for option, expected in mix:
    values = {r: g for _, _, g, r in ui.slots_in_text(mixed_text, option)}
    assert all(values.get(r) == v for r, v in ui.choice_values(expected, option).items()), option.name
check("mixed tmux options compose in one file without clobbering each other", True)

# Apply on an isolated copy of the dotfiles tree; never touch host config.
with tempfile.TemporaryDirectory(prefix="zdui-test.") as td:
    # Canonicalize so logged paths match zd-ui's resolved ROOT on macOS
    # (/var is a symlink to /private/var).
    root = Path(td).resolve()
    (root / "scripts" / "zd-ui").mkdir(parents=True)
    for name in ("zd-ui.py", "pairs.json", "glyphs.json", "choices.json"):
        shutil.copy2(script_dir / name, root / "scripts" / "zd-ui" / name)
    shutil.copytree(dotfiles / "colors", root / "colors")
    shutil.copytree(dotfiles / "fzf", root / "fzf")
    originals = {}
    for option in ui.OPTIONS:
        dest = root / option.relpath
        dest.parent.mkdir(parents=True, exist_ok=True)
        if option.relpath not in originals:
            shutil.copy2(dotfiles / option.relpath, dest)
            originals[option.relpath] = dest.read_bytes()
    script = str(root / "scripts" / "zd-ui" / "zd-ui.py")
    stub = root / "bin"
    stub.mkdir()
    tmux_log = root / "tmux-source.log"
    tmux_log.write_text("")
    (stub / "tmux").write_text("#!/usr/bin/env bash\nprintf '%s\\n' \"$*\" >> \"$TMUX_LOG\"\n")
    (stub / "tmux").chmod(0o755)
    (stub / "fzf").write_text(
        "#!/usr/bin/env bash\n"
        "count=0\n"
        "[[ -f \"$FZF_COUNT\" ]] && read -r count < \"$FZF_COUNT\"\n"
        "count=$((count + 1))\n"
        "printf '%s\\n' \"$count\" > \"$FZF_COUNT\"\n"
        "cat > \"${FZF_CAPTURE}.${count}\"\n"
        "printf '%s\\n' \"$@\" > \"${FZF_ARGS}.${count}\"\n"
        "printf '%s\\n' \"$FZF_DEFAULT_OPTS_FILE\" > \"${FZF_OPTS}.${count}\"\n"
        "printf '%s\\n' \"${ZD_UI_STAGED:-}\" > \"${FZF_STAGED}.${count}\"\n"
        "out_var=\"FZF_OUT_${count}\"\n"
        "exit_var=\"FZF_EXIT_${count}\"\n"
        "[[ -n \"${!exit_var:-}\" ]] && exit \"${!exit_var}\"\n"
        "printf '%b' \"${!out_var:-}\"\n"
    )
    (stub / "fzf").chmod(0o755)
    capture, arglog, optlog, countfile, staged_log = (
        root / n for n in ("fzf-input", "fzf-args", "fzf-opts", "fzf-count", "fzf-staged")
    )
    env = {
        **os.environ,
        "PATH": f"{stub}:{os.environ['PATH']}",
        "TMUX_LOG": str(tmux_log),
        "FZF_CAPTURE": str(capture),
        "FZF_ARGS": str(arglog),
        "FZF_OPTS": str(optlog),
        "FZF_COUNT": str(countfile),
        "FZF_STAGED": str(staged_log),
    }
    env.pop("FZF_DEFAULT_OPTS_FILE", None)
    env.pop("ZD_UI_STAGED", None)

    def run(*args, **overrides):
        return subprocess.run([sys.executable, script, *args], capture_output=True, text=True, check=True, env={**env, **overrides})

    def reset():
        for rel, data in originals.items():
            (root / rel).write_bytes(data)
        tmux_log.write_text("")
        countfile.unlink(missing_ok=True)
        for prefix in (capture, arglog, optlog, staged_log):
            for f in root.glob(prefix.name + ".*"):
                f.unlink()

    out = run("--check").stdout
    assert "tmux-status-lengths" in out and "glyphs" in out
    check("--check validates catalogs and all 18 options", True)

    controls = run("--controls").stdout
    assert "Interactive workflow" in controls and "Review menu" in controls and "CLI commands" in controls
    for key in ("Ctrl-B", "Ctrl-G", "Ctrl-R", "--set", "--no-apply", "--controls"):
        assert key in controls, key
    assert "--controls" in run("--help").stdout
    assert not countfile.exists(), "--controls must not invoke fzf"
    check("--controls documents interactive keys and CLI commands", True)

    base_preview = run("--preview-program", "tmux").stdout
    staged_payload = json.dumps({"tmux-status-position": "bottom", "tmux-windows": "flame-thick"})
    staged_preview = run("--preview-program", "tmux", ZD_UI_STAGED=staged_payload).stdout
    assert "Top (current)" in base_preview and "Pixelated squares big" in base_preview
    assert "Bottom" in staged_preview and "Flame thick" in staged_preview
    check("--preview-program overlays staged choices", True)

    base_sib = run("--preview-choice", "tmux-icon-active-window", "active-window-eddc").stdout
    staged_sib = run(
        "--preview-choice", "tmux-icon-active-window", "active-window-eddc",
        ZD_UI_STAGED=json.dumps({"tmux-windows": "flame-thick"}),
    ).stdout
    assert "" in staged_sib and "" not in base_sib
    check("--preview-choice uses staged sibling options", True)

    custom_tmux = (root / ".tmux.conf").read_text()
    custom_line = next(l for l in custom_tmux.splitlines() if "window-status-separator" in l)
    custom_tmux = custom_tmux.replace(custom_line, 'set -g window-status-separator "#[fg=${zd_custom},bold] Z "')
    (root / ".tmux.conf").write_text(custom_tmux, encoding="utf-8")
    assert run("--preview-program", "tmux").stdout
    assert run("--preview-choice", "tmux-window-sep-color", "zd_cyan").stdout
    assert run("--preview-choice", "tmux-icon-active-window", "active-window-eddc").stdout
    check("previews survive custom on-disk slot values", True)
    reset()

    d = run("--diff", "tmux-alerts", "cod").stdout
    assert "a/.tmux.conf" in d and "\x1b[38;2;" in d
    check("--diff prints coloured single-option diff", True)

    # Every glyph option accepts a "none" choice that clears the glyph.
    none_cases = [
        ("tmux-window-sep-glyph", "separator-none"),
        ("tmux-icon-session", "session-none"),
        ("tmux-icon-active-window", "active-window-none"),
        ("tmux-icon-date", "date-none"),
        ("tmux-icon-clock", "clock-none"),
        ("tmux-icon-divider", "divider-none"),
        ("tmux-tab-ellipsis", "ellipsis-none"),
    ]
    for name, cid in none_cases:
        reset()
        opt = ui.OPTION_BY_NAME[name]
        choice = ui.find_choice(opt, cid, cat)
        assert choice["char"] == ""
        expected = ui.render_option(originals[opt.relpath].decode(), opt, ui.choice_values(choice, opt))
        run("--set", name, cid)
        assert (root / opt.relpath).read_text() == expected
        assert re.search(rf"^{re.escape(name)}\s+{re.escape(cid)}\s+\(none\)$", run("--current").stdout, re.M)
        assert "\x1b[38;2;" in run("--preview-choice", name, cid).stdout
    check("all 7 glyph options apply a no-glyph choice, detect as (none), and preview cleanly", True)

    # No-glyph window separator keeps spacing and can be switched back to a glyph.
    # Start from a known glyph so the assertion is independent of current .tmux.conf.
    reset()
    run("--set", "tmux-window-sep-glyph", "separator-2503")
    d = run("--diff", "tmux-window-sep-glyph", "separator-none").stdout
    assert '+set -g window-status-separator "#[fg=${zd_green},bold]  "' in d
    check("--diff shows no-glyph window separator change", True)
    run("--set", "tmux-window-sep-glyph", "separator-none")
    assert 'set -g window-status-separator "#[fg=${zd_green},bold]  "' in (root / ".tmux.conf").read_text()
    assert "║" not in (root / ".tmux.conf").read_text()
    run("--set", "tmux-window-sep-glyph", "separator-2502")
    assert 'set -g window-status-separator "#[fg=${zd_green},bold] │ "' in (root / ".tmux.conf").read_text()
    check("window separator toggles between no glyph and a glyph", True)

    reset()
    cases = [
        ("tmux-window-sep-glyph", "separator-276f"),
        ("tmux-window-sep-color", "zd_cyan"),
        ("tmux-icon-session", "session-f120"),
        ("tmux-icon-active-window", "active-window-f0633"),
        ("tmux-icon-date", "date-f073"),
        ("tmux-icon-clock", "clock-ec75"),
        ("tmux-icon-divider", "divider-2503"),
        ("tmux-alerts", "cod"),
        ("tmux-tab-ellipsis", "ellipsis-ea7c"),
        ("tmux-status-position", "bottom"),
        ("tmux-status-justify", "left"),
        ("tmux-pane-border-status", "off"),
        ("tmux-pane-border-lines", "rounded"),
        ("tmux-status-lengths", "40-80"),
        ("tmux-windows", "flame-thick"),
        ("tmux-panes", "flame-thick"),
    ]
    state = {rel: data.decode() for rel, data in originals.items()}
    tmux_changes = 0
    for name, cid in cases:
        opt = ui.OPTION_BY_NAME[name]
        choice = ui.find_choice(opt, cid, cat)
        before = (root / ".tmux.conf").read_bytes() if opt.relpath == ".tmux.conf" else None
        run("--set", name, cid)
        state[opt.relpath] = ui.render_option(state[opt.relpath], opt, ui.choice_values(choice, opt))
        assert (root / opt.relpath).read_text() == state[opt.relpath], (name, cid)
        if before is not None and (root / ".tmux.conf").read_bytes() != before:
            tmux_changes += 1
    assert len(tmux_log.read_text().splitlines()) == tmux_changes
    assert '#[bg=${zd_surface},fg=#{?@pane_alert,${zd_cyan_fmt},${zd_green_fmt}},bold]  #P:"' in (root / ".tmux.conf").read_text()
    check("--set applies all 16 tmux options, pads flame panes, and sources tmux.conf on change", True)

    # Switching from a decorative pair (flames) to rounded removes the extra pane pad.
    run("--set", "tmux-panes", "rounded")
    assert '#[bg=${zd_surface},fg=#{?@pane_alert,${zd_cyan_fmt},${zd_green_fmt}},bold] #P:"' in (root / ".tmux.conf").read_text()
    check("switching panes to rounded restores single-space pane title padding", True)

    # Idempotent repeat + yazi-only change without tmux reload.
    before_tmux = (root / ".tmux.conf").read_bytes()
    run("--set", "tmux-panes", "rounded")
    assert (root / ".tmux.conf").read_bytes() == before_tmux
    assert len(tmux_log.read_text().splitlines()) == tmux_changes + 1
    reset()
    run("--set", "yazi", "flame-thick", "--no-reload")
    assert "separator_open  = \"\"" in (root / "yazi/theme.toml").read_text()
    assert (root / ".tmux.conf").read_bytes() == originals[".tmux.conf"]
    assert tmux_log.read_text() == ""
    check("--no-reload and non-tmux options keep tmux untouched", True)

    # Repeatable OPTION=CHOICE applies multiple settings in one combined diff.
    reset()
    proc = run(
        "--set", "tmux-status-position=bottom",
        "--set", "tmux-windows=flame-thick",
        "--set", "yazi=pixels-big",
    )
    assert "--- a/.tmux.conf" in proc.stdout and "--- a/yazi/theme.toml" in proc.stdout
    assert "set -g status-position bottom" in (root / ".tmux.conf").read_text()
    assert (root / "yazi/theme.toml").read_bytes() != originals["yazi/theme.toml"]
    assert tmux_log.read_text().splitlines() == [f"source-file {root / '.tmux.conf'}"]
    check("repeatable --set applies multi-tool choices with one reload", True)

    # Repeatable --diff shows a combined coloured diff without writing.
    reset()
    proc = run("--diff", "tmux-status-position=bottom", "--diff", "yazi=pixels-big")
    assert "\x1b[38;2;" in proc.stdout
    assert "--- a/.tmux.conf" in proc.stdout and "--- a/yazi/theme.toml" in proc.stdout
    assert all((root / rel).read_bytes() == data for rel, data in originals.items())
    assert tmux_log.read_text() == ""
    check("repeatable --diff prints combined coloured diff without writing", True)

    # --plan accepts a JSON list from a file and a JSON object from stdin.
    reset()
    plan_file = root / "plan.json"
    plan_file.write_text(json.dumps([
        {"option": "tmux-status-position", "choice": "bottom"},
        {"option": "yazi", "choice": "pixels-big"},
    ]), encoding="utf-8")
    proc = run("--plan", str(plan_file), "--no-apply")
    assert "--- a/.tmux.conf" in proc.stdout and "--- a/yazi/theme.toml" in proc.stdout
    assert (root / ".tmux.conf").read_bytes() == originals[".tmux.conf"]
    check("--plan JSON list with --no-apply shows combined diff", True)

    proc = subprocess.run(
        [sys.executable, script, "--plan", "-"],
        input=json.dumps({"tmux-status-position": "bottom", "yazi": "pixels-big"}),
        capture_output=True, text=True, check=True, env=env,
    )
    assert "set -g status-position bottom" in (root / ".tmux.conf").read_text()
    assert (root / "yazi/theme.toml").read_bytes() != originals["yazi/theme.toml"]
    assert tmux_log.read_text().splitlines() == [f"source-file {root / '.tmux.conf'}"]
    check("--plan JSON object on stdin applies multiple settings", True)

    reset()
    plan_file.write_text(json.dumps([["tmux-status-position", "bottom"], ["yazi", "pixels-big"]]), encoding="utf-8")
    run("--plan", str(plan_file), "--no-reload")
    assert "set -g status-position bottom" in (root / ".tmux.conf").read_text()
    assert (root / "yazi/theme.toml").read_bytes() != originals["yazi/theme.toml"]
    assert tmux_log.read_text() == ""
    check("--plan JSON array-pair form applies multiple settings", True)

    reset()
    run("--set", "tmux-status-position=bottom", "yazi=pixels-big")
    assert "set -g status-position bottom" in (root / ".tmux.conf").read_text()
    assert (root / "yazi/theme.toml").read_bytes() != originals["yazi/theme.toml"]
    check("--set accepts multiple = pairs under one flag", True)

    # Invalid plan / pair inputs fail closed without writing.
    reset()
    for args, stdin_data in (
        (["--plan", "-"], "not json"),
        (["--plan", "-"], '{"unknown": "bottom"}'),
        (["--set", "tmux-status-position=unknown"], None),
    ):
        p = subprocess.run(
            [sys.executable, script, *args], input=stdin_data,
            capture_output=True, text=True, env=env,
        )
        assert p.returncode == 1 and "error:" in p.stderr, (args, p.stderr)
    assert all((root / rel).read_bytes() == data for rel, data in originals.items())
    check("invalid --plan and --set inputs fail closed", True)

    # Step 1: program picker asks first, with dotfiles fzf theme.
    reset()
    proc = run("--no-apply", FZF_EXIT_1="130")
    lines = Path(f"{capture}.1").read_text().splitlines()
    assert [line.split("\t")[0] for line in lines] == ["yazi", "nvim", "tmux"]
    assert all("\x1b[38;2;" in line and "48;2;" in line for line in lines)
    args1 = Path(f"{arglog}.1").read_text()
    assert "--multi" in args1 and "--preview-program {1}" in args1
    assert Path(f"{optlog}.1").read_text().strip() == str(root / "fzf" / "fzf.conf")
    assert not proc.stdout and not Path(f"{capture}.2").exists()
    check("step 1 program picker uses dotfiles fzf theme and cancels cleanly", True)

    # Full 3-step flow: program -> options -> per-option choices.
    reset()
    proc = run(
        FZF_OUT_1="tmux\n",
        FZF_OUT_2="tmux-windows\ntmux-window-sep-glyph\ntmux-status-position\n",
        FZF_OUT_3="flame-thick\n",
        FZF_OUT_4="separator-276f\n",
        FZF_OUT_5="bottom\n",
        FZF_OUT_6="apply\n",
    )
    assert "Review: combined diff (3 setting(s))" in Path(f"{arglog}.6").read_text()
    a1, a2 = Path(f"{arglog}.1").read_text(), Path(f"{arglog}.2").read_text()
    a3, a4, a5 = (Path(f"{arglog}.{i}").read_text() for i in (3, 4, 5))
    assert "--preview-program {1}" in a1
    assert "--preview-option {1}" in a2 and "tmux-status-position" in Path(f"{capture}.2").read_text()
    assert all("?:toggle-preview" in Path(f"{arglog}.{i}").read_text() for i in (1, 2, 3))
    assert "--preview-choice tmux-windows {1}" in a3
    assert "--preview-choice tmux-window-sep-glyph {1}" in a4
    assert "--preview-choice tmux-status-position {1}" in a5
    text = (root / ".tmux.conf").read_text()
    assert all(g == "" if r == "open" else g == ""
               for _, _, g, r in ui.slots_in_text(text, ui.OPTION_BY_NAME["tmux-windows"]))
    assert "bold] ❯ " in text and "set -g status-position bottom" in text
    assert (root / "yazi/theme.toml").read_bytes() == originals["yazi/theme.toml"]
    assert tmux_log.read_text().splitlines() == [f"source-file {root / '.tmux.conf'}"]
    assert "--- a/.tmux.conf" in proc.stdout and "reloaded tmux" in proc.stdout
    assert "Step 3 (2/3):" in a4 and "Step 3 (3/3):" in a5
    check("3-step flow configures chosen tmux options with previews and reloads once", True)

    # --no-apply prints combined diff without writing.
    reset()
    proc = run("--no-apply", FZF_OUT_1="yazi\n", FZF_OUT_2="pixels-big\n")
    assert "separator_open" in proc.stdout
    assert (root / "yazi/theme.toml").read_bytes() == originals["yazi/theme.toml"]
    check("--no-apply shows diff and leaves files untouched", True)

    # Esc at any step aborts atomically.
    reset()
    run(FZF_EXIT_1="130")
    assert not Path(f"{capture}.2").exists()
    check("cancelling program picker aborts before options", True)

    reset()
    run(FZF_OUT_1="tmux\n", FZF_EXIT_2="130")
    assert not Path(f"{capture}.3").exists()
    check("cancelling option picker aborts before choices", True)

    reset()
    run(FZF_OUT_1="tmux\n", FZF_OUT_2="tmux-windows\ntmux-status-position\n",
        FZF_OUT_3="flame-thick\n", FZF_EXIT_4="130")
    assert all((root / rel).read_bytes() == data for rel, data in originals.items())
    assert tmux_log.read_text() == ""
    check("cancelling a later choice picker leaves all files untouched", True)

    # Ctrl-B from the value menu returns to the option menu and keeps staged picks.
    reset()
    proc = run(
        FZF_OUT_1="tmux\n",
        FZF_OUT_2="tmux-windows\ntmux-status-position\n",
        FZF_OUT_3="ctrl-b\nflame-thick\n",
        FZF_OUT_4="tmux-windows\ntmux-status-position\n",
        FZF_OUT_5="\nflame-thick\n",
        FZF_OUT_6="\nbottom\n",
        FZF_OUT_7="apply\n",
    )
    a3, a4 = (Path(f"{arglog}.{i}").read_text() for i in (3, 4))
    assert "--expect=ctrl-b,ctrl-g" in a3 and "--expect=ctrl-b,ctrl-r,ctrl-g,ctrl-x" in a4
    assert "Ctrl-B back" in a3 and "Ctrl-B back" in a4
    assert not Path(f"{staged_log}.1").read_text().strip()
    assert "flame-thick" in Path(f"{staged_log}.6").read_text()
    assert "tmux-windows" in Path(f"{capture}.4").read_text()
    assert "●" in Path(f"{capture}.5").read_text(), "staged choice not marked in value menu"
    text = (root / ".tmux.conf").read_text()
    assert "set -g status-position bottom" in text
    assert all(g == "" if r == "open" else g == ""
               for _, _, g, r in ui.slots_in_text(text, ui.OPTION_BY_NAME["tmux-windows"]))
    assert "--- a/.tmux.conf" in proc.stdout and "reloaded tmux" in proc.stdout
    check("Ctrl-B from value returns to options and applies multiple settings", True)

    # Ctrl-B from the option menu returns to the program/tool menu.
    reset()
    proc = run(
        "--no-apply",
        FZF_OUT_1="tmux\n",
        FZF_OUT_2="ctrl-b\n",
        FZF_OUT_3="yazi\n",
        FZF_OUT_4="pixels-big\n",
    )
    assert "--preview-program {1}" in Path(f"{arglog}.3").read_text()
    assert "--preview-choice yazi {1}" in Path(f"{arglog}.4").read_text()
    assert "separator_open" in proc.stdout
    check("Ctrl-B from options returns to program menu and switches tools", True)

    # Ctrl-B on a single-option tool skips its option menu and goes to programs.
    reset()
    run(
        "--no-apply",
        FZF_OUT_1="yazi\n",
        FZF_OUT_2="ctrl-b\npixels-big\n",
        FZF_OUT_3="nvim\n",
        FZF_OUT_4="rounded\n",
    )
    assert "--preview-program {1}" in Path(f"{arglog}.3").read_text()
    assert "--preview-choice nvim {1}" in Path(f"{arglog}.4").read_text()
    check("Ctrl-B from a single-option value goes straight to program menu", True)

    # Back from a value only revisits that program's option menu and keeps staged picks.
    reset()
    proc = run(
        FZF_OUT_1="tmux\nyazi\n",
        FZF_OUT_2="tmux-windows\ntmux-status-position\n",
        FZF_OUT_3="flame-thick\n",
        FZF_OUT_4="ctrl-b\n",
        FZF_OUT_5="tmux-windows\ntmux-status-position\n",
        FZF_OUT_6="bottom\n",
        FZF_OUT_7="pixels-big\n",
        FZF_OUT_8="apply\n",
    )
    assert "--preview-choice tmux-status-position {1}" in Path(f"{arglog}.6").read_text()
    assert "--preview-choice yazi {1}" in Path(f"{arglog}.7").read_text()
    assert "●" in Path(f"{capture}.4").read_text(), "staged value not marked in value menu"
    tmux_text = (root / ".tmux.conf").read_text()
    yazi_text = (root / "yazi/theme.toml").read_text()
    assert "set -g status-position bottom" in tmux_text
    assert "separator_open" in yazi_text and yazi_text != originals["yazi/theme.toml"].decode()
    assert "--- a/yazi/theme.toml" in proc.stdout
    check("back navigation skips unchanged menus and keeps staged values", True)

    # Ctrl-R re-picks only the chosen option and leaves other pending values intact.
    reset()
    run(
        FZF_OUT_1="tmux\n",
        FZF_OUT_2="tmux-windows\ntmux-status-position\n",
        FZF_OUT_3="flame-thick\n",
        FZF_OUT_4="ctrl-b\n",
        FZF_OUT_5="ctrl-r\ntmux-windows\n",
        FZF_OUT_6="rounded\n",
        FZF_OUT_7="bottom\n",
        FZF_OUT_8="apply\n",
    )
    a5 = Path(f"{arglog}.5").read_text()
    assert "--expect=ctrl-b,ctrl-r,ctrl-g,ctrl-x" in a5 and "Ctrl-R re-pick" in a5
    assert "--preview-choice tmux-windows {1}" in Path(f"{arglog}.6").read_text()
    assert "--preview-choice tmux-status-position {1}" in Path(f"{arglog}.7").read_text()
    tmux_text = (root / ".tmux.conf").read_text()
    assert "set -g status-position bottom" in tmux_text
    assert "●" in Path(f"{capture}.6").read_text(), "re-picked choice not marked"
    check("Ctrl-R re-picks only the selected option and keeps other values", True)

    # Deselecting a program on back prunes its staged values.
    reset()
    run(
        "--no-apply",
        FZF_OUT_1="tmux\nyazi\n",
        FZF_OUT_2="tmux-windows\ntmux-status-position\n",
        FZF_OUT_3="flame-thick\n",
        FZF_OUT_4="ctrl-b\n",
        FZF_OUT_5="ctrl-b\n",
        FZF_OUT_6="yazi\n",
        FZF_OUT_7="pixels-big\n",
    )
    assert (root / ".tmux.conf").read_bytes() == originals[".tmux.conf"]
    assert "--preview-program {1}" in Path(f"{arglog}.6").read_text()
    assert "--preview-choice yazi {1}" in Path(f"{arglog}.7").read_text()
    check("deselecting a program prunes its staged values", True)

    # Ctrl-G from a value jumps straight to the program menu, keeping staged picks.
    reset()
    proc = run(
        "--no-apply",
        FZF_OUT_1="tmux\n",
        FZF_OUT_2="tmux-windows\ntmux-status-position\n",
        FZF_OUT_3="flame-thick\n",
        FZF_OUT_4="ctrl-g\n",
        FZF_OUT_5="tmux\nyazi\n",
        FZF_OUT_6="bottom\n",
        FZF_OUT_7="pixels-big\n",
    )
    assert "--preview-program {1}" in Path(f"{arglog}.5").read_text()
    assert "--preview-choice tmux-status-position {1}" in Path(f"{arglog}.6").read_text()
    assert "--preview-choice yazi {1}" in Path(f"{arglog}.7").read_text()
    assert "--- a/.tmux.conf" in proc.stdout and "--- a/yazi/theme.toml" in proc.stdout
    check("Ctrl-G from value jumps to programs and keeps staged values", True)

    # Ctrl-G from options jumps to the program menu too.
    reset()
    run(
        "--no-apply",
        FZF_OUT_1="tmux\n",
        FZF_OUT_2="ctrl-g\n",
        FZF_OUT_3="nvim\n",
        FZF_OUT_4="rounded\n",
    )
    assert "--preview-program {1}" in Path(f"{arglog}.3").read_text()
    assert "--preview-choice nvim {1}" in Path(f"{arglog}.4").read_text()
    check("Ctrl-G from options jumps to programs", True)

    # Review cancel and Esc leave all files untouched.
    for exit_key, label in ((None, "cancel"), ("130", "Esc")):
        reset()
        overrides = {
            "FZF_OUT_1": "tmux\n",
            "FZF_OUT_2": "tmux-status-position\n",
            "FZF_OUT_3": "bottom\n",
            "FZF_OUT_4": "cancel\n",
        }
        if exit_key:
            overrides["FZF_EXIT_4"] = exit_key
        run(**overrides)
        assert "Review: combined diff (1 setting(s))" in Path(f"{arglog}.4").read_text()
        assert (root / ".tmux.conf").read_bytes() == originals[".tmux.conf"]
        assert tmux_log.read_text() == ""
        check(f"review {label} aborts before writing", True)

    # Review "more" returns to menus with staged choices and applies the combined diff.
    reset()
    proc = run(
        FZF_OUT_1="tmux\n",
        FZF_OUT_2="tmux-status-position\n",
        FZF_OUT_3="bottom\n",
        FZF_OUT_4="more\n",
        FZF_OUT_5="tmux\n",
        FZF_OUT_6="tmux-status-position\ntmux-windows\n",
        FZF_OUT_7="flame-thick\n",
        FZF_OUT_8="apply\n",
    )
    assert "1 staged" in Path(f"{capture}.5").read_text()
    assert "✓" in Path(f"{capture}.6").read_text()
    assert "--preview-program {1}" in Path(f"{arglog}.5").read_text()
    assert "Review: combined diff (2 setting(s))" in Path(f"{arglog}.8").read_text()
    text = (root / ".tmux.conf").read_text()
    assert "set -g status-position bottom" in text
    assert all(g == "" if r == "open" else g == ""
               for _, _, g, r in ui.slots_in_text(text, ui.OPTION_BY_NAME["tmux-windows"]))
    assert "--- a/.tmux.conf" in proc.stdout and "reloaded tmux" in proc.stdout
    check("review more stages another setting before applying", True)

    # Ctrl-B or Ctrl-G from options then confirming the same program re-opens its options menu.
    for back_key in ("ctrl-b", "ctrl-g"):
        reset()
        run(
            FZF_OUT_1="tmux\n",
            FZF_OUT_2=f"{back_key}\n",
            FZF_OUT_3="tmux\n",
            FZF_OUT_4="tmux-windows\n",
            FZF_OUT_5="flame-thick\n",
            FZF_OUT_6="apply\n",
        )
        assert "--preview-program {1}" in Path(f"{arglog}.3").read_text()
        assert "--preview-option {1}" in Path(f"{arglog}.4").read_text()
        assert all(g == "" if r == "open" else g == ""
                   for _, _, g, r in ui.slots_in_text((root / ".tmux.conf").read_text(), ui.OPTION_BY_NAME["tmux-windows"]))
        check(f"{back_key} from options keeps the same program's option menu", True)

    # Ctrl-R on the first (unconfirmed) option menu re-picks selected options.
    reset()
    run(
        FZF_OUT_1="tmux\n",
        FZF_OUT_2="ctrl-r\ntmux-status-position\n",
        FZF_OUT_3="bottom\n",
        FZF_OUT_4="apply\n",
    )
    assert "set -g status-position bottom" in (root / ".tmux.conf").read_text()
    check("Ctrl-R on first option menu re-picks selected options", True)

    # Preselected --option mode has no navigation menus to go back to.
    reset()
    run("--option", "tmux-status-position", "--no-apply", FZF_EXIT_1="130")
    assert "--expect" not in Path(f"{arglog}.1").read_text()
    assert "Ctrl-B back" not in Path(f"{arglog}.1").read_text()
    check("preselected --option mode does not advertise unusable back keys", True)

    # Review temp diff file is removed on cancel.
    reset()
    review_tmp = root / "tmp-reviews"
    review_tmp.mkdir()
    subprocess.run(
        [sys.executable, script],
        input=None, capture_output=True, text=True,
        env={
            **env, "TMPDIR": str(review_tmp),
            "FZF_OUT_1": "tmux\n", "FZF_OUT_2": "tmux-status-position\n",
            "FZF_OUT_3": "bottom\n", "FZF_OUT_4": "cancel\n",
        },
        check=True,
    )
    assert not list(review_tmp.glob("zd-ui-review-*.diff")), "review temp diff leaked"
    check("review diff temp file is cleaned up on cancel", True)

    # Config drift is detected before applying.
    orig_root = ui.ROOT
    ui.ROOT = root
    try:
        snapshot = ui.snapshot_configs()
        (root / ".tmux.conf").write_text("changed externally\n", encoding="utf-8")
        try:
            ui.check_no_drift(snapshot)
        except ui.UIEditorError:
            check("external config drift is detected", True)
        else:
            raise AssertionError("external config drift was not detected")
    finally:
        ui.ROOT = orig_root
    reset()

    # write_plan stages all files before replacing any, leaving configs intact on failure.
    yazi_dir = root / "yazi"
    yazi_dir.chmod(0o500)
    try:
        p = subprocess.run(
            [sys.executable, "-c",
             "import importlib.util, sys; "
             "spec = importlib.util.spec_from_file_location('zd', sys.argv[1]); "
             "m = importlib.util.module_from_spec(spec); sys.modules['zd'] = m; spec.loader.exec_module(m); "
             "m.ROOT = __import__('pathlib').Path(sys.argv[2]); "
             "m.write_plan({'.tmux.conf': (m.read_option(m.OPTION_BY_NAME['tmux-status-position']), "
             "m.render_option(m.read_option(m.OPTION_BY_NAME['tmux-status-position']), "
             "m.OPTION_BY_NAME['tmux-status-position'], "
             "m.choice_values(m.find_choice(m.OPTION_BY_NAME['tmux-status-position'], 'bottom', m.load_catalogs()), "
             "m.OPTION_BY_NAME['tmux-status-position']))), "
             "'yazi/theme.toml': ('a', 'b')}, reload=False)",
             script, str(root)],
            capture_output=True, text=True, env=env,
        )
        assert p.returncode != 0, "expected write_plan failure"
        assert (root / ".tmux.conf").read_bytes() == originals[".tmux.conf"]
        assert not list(root.glob("yazi/theme.toml.*")), "temp file leaked"
    finally:
        yazi_dir.chmod(0o755)
    check("write_plan leaves configs untouched and no temp files on failure", True)

    # Revisiting options adds a setting instead of replacing the first staged one.
    reset()
    run(
        FZF_OUT_1="tmux\n",
        FZF_OUT_2="tmux-status-position\ntmux-windows\n",
        FZF_OUT_3="flame-thick\n",
        FZF_OUT_4="ctrl-b\n",
        FZF_OUT_5="tmux-status-position\n",  # only the new option selected on revisit
        FZF_OUT_6="bottom\n",
        FZF_OUT_7="apply\n",
    )
    text = (root / ".tmux.conf").read_text()
    assert "set -g status-position bottom" in text
    assert all(g == "" if r == "open" else g == ""
               for _, _, g, r in ui.slots_in_text(text, ui.OPTION_BY_NAME["tmux-windows"]))
    check("revisiting options accumulates settings rather than replacing them", True)

    # Review "more" with only a new option selected keeps prior staged settings.
    reset()
    run(
        FZF_OUT_1="tmux\n",
        FZF_OUT_2="tmux-status-position\n",
        FZF_OUT_3="bottom\n",
        FZF_OUT_4="more\n",
        FZF_OUT_5="tmux\n",
        FZF_OUT_6="tmux-windows\n",
        FZF_OUT_7="flame-thick\n",
        FZF_OUT_8="apply\n",
    )
    text = (root / ".tmux.conf").read_text()
    assert "set -g status-position bottom" in text
    assert all(g == "" if r == "open" else g == ""
               for _, _, g, r in ui.slots_in_text(text, ui.OPTION_BY_NAME["tmux-windows"]))
    check("review more accumulates settings rather than replacing them", True)

    # Ctrl-X in options explicitly clears staged options for that program.
    reset()
    run(
        FZF_OUT_1="tmux\n",
        FZF_OUT_2="tmux-status-position\ntmux-windows\n",
        FZF_OUT_3="flame-thick\n",
        FZF_OUT_4="ctrl-b\n",
        FZF_OUT_5="ctrl-x\n",
        FZF_OUT_6="tmux-status-position\n",
        FZF_OUT_7="bottom\n",
        FZF_OUT_8="apply\n",
    )
    assert "Ctrl-X clear" in Path(f"{arglog}.5").read_text()
    text = (root / ".tmux.conf").read_text()
    assert "set -g status-position bottom" in text
    assert all(g == "" if r == "open" else g == ""
               for _, _, g, r in ui.slots_in_text(text, ui.OPTION_BY_NAME["tmux-windows"])), \
        "Ctrl-X did not clear previous option"
    check("Ctrl-X clears staged options for the program", True)
PY
