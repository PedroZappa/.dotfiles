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
import re
import shutil
import subprocess
import sys
import tempfile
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
cmap = __import__("fontTools.ttLib", fromlist=["TTFont"]).TTFont("/usr/share/fonts/TTF/SymbolsNerdFont-Regular.ttf").getBestCmap()
check("all catalog glyphs exist in installed Nerd Font (or are standard Unicode)", all(
    int(code, 16) in cmap
    for p in pairs for code in (p["open"], p["close"])
) and all(int(g["code"], 16) in cmap for g in glyphs if g.get("code") and int(g["code"], 16) >= 0xE000))
glyph_groups = {g["group"] for g in glyphs}
none_choices = [g for g in glyphs if g["name"] == "none"]
check("every glyph group has a no-glyph choice", {g["group"] for g in none_choices} == glyph_groups
      and all(g["code"] == "" and g["char"] == "" for g in none_choices))
check("all 18 options defined with unique names", len(ui.OPTIONS) == 18 and len(ui.OPTION_BY_NAME) == 18)
assert ui.parse_expect("ctrl-b\nflame-thick\n") == ("ctrl-b", ["flame-thick"])
assert ui.parse_expect("\nflame-thick\n") == ("", ["flame-thick"])
assert ui.parse_expect("tmux-windows\n") == ("", ["tmux-windows"])
check("parse_expect handles fzf --expect sentinel and stub output", True)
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
    root = Path(td)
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
        "out_var=\"FZF_OUT_${count}\"\n"
        "exit_var=\"FZF_EXIT_${count}\"\n"
        "[[ -n \"${!exit_var:-}\" ]] && exit \"${!exit_var}\"\n"
        "printf '%b' \"${!out_var:-}\"\n"
    )
    (stub / "fzf").chmod(0o755)
    capture, arglog, optlog, countfile = (root / n for n in ("fzf-input", "fzf-args", "fzf-opts", "fzf-count"))
    env = {
        **os.environ,
        "PATH": f"{stub}:{os.environ['PATH']}",
        "TMUX_LOG": str(tmux_log),
        "FZF_CAPTURE": str(capture),
        "FZF_ARGS": str(arglog),
        "FZF_OPTS": str(optlog),
        "FZF_COUNT": str(countfile),
    }
    env.pop("FZF_DEFAULT_OPTS_FILE", None)

    def run(*args, **overrides):
        return subprocess.run([sys.executable, script, *args], capture_output=True, text=True, check=True, env={**env, **overrides})

    def reset():
        for rel, data in originals.items():
            (root / rel).write_bytes(data)
        tmux_log.write_text("")
        countfile.unlink(missing_ok=True)
        for prefix in (capture, arglog, optlog):
            for f in root.glob(prefix.name + ".*"):
                f.unlink()

    out = run("--check").stdout
    assert "tmux-status-lengths" in out and "glyphs" in out
    check("--check validates catalogs and all 18 options", True)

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
    )
    a1, a2 = Path(f"{arglog}.1").read_text(), Path(f"{arglog}.2").read_text()
    a3, a4, a5 = (Path(f"{arglog}.{i}").read_text() for i in (3, 4, 5))
    assert "--preview-program {1}" in a1
    assert "--preview-option {1}" in a2 and "tmux-status-position" in Path(f"{capture}.2").read_text()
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
    )
    a3, a4 = (Path(f"{arglog}.{i}").read_text() for i in (3, 4))
    assert "--expect=ctrl-b" in a3 and "--expect=ctrl-b" in a4
    assert "Ctrl-B back" in a3 and "Ctrl-B back" in a4
    assert "✓" in Path(f"{capture}.4").read_text(), "staged option not marked in option menu"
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
PY
