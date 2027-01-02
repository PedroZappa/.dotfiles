#!/usr/bin/env python3
"""Preview and switch status-bar icons, separators, and tmux presentation.

Interactive flow:
  1. choose program(s) with fzf (yazi, nvim, tmux)
  2. choose which options to configure for each program
  3. pick a value for each option with a live ANSI preview in dotfiles colors
  4. review the combined diff, then apply (sources tmux.conf if tmux changed)

Ctrl-B steps back one menu (value -> options -> programs) while keeping the
selections already made, so one run can configure multiple settings.

Catalog data: pairs.json, glyphs.json, choices.json (Nerd Font 3.5.1 names).
"""

from __future__ import annotations

import argparse
import difflib
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
import tomllib
from dataclasses import dataclass
from pathlib import Path

SCRIPT = Path(__file__).resolve()
ROOT = SCRIPT.parents[2]
HERE = SCRIPT.parent
PALETTE_PATH = ROOT / "colors" / "zedro-dracula.toml"


@dataclass(frozen=True)
class Target:
    name: str
    program: str
    label: str
    relpath: str
    kind: str
    catalog: str  # "pairs", "glyphs:<group>", or "choices:<key>"
    slots: tuple[tuple[str, str], ...]  # (regex with value in group 2, role)
    expected_slots: int = 0  # defaults to len(slots); override for alternating patterns

    def __post_init__(self) -> None:
        if not self.expected_slots:
            object.__setattr__(self, "expected_slots", len(self.slots))


OPTIONS: tuple[Target, ...] = (
    Target(
        "yazi", "yazi", "Yazi status separators", "yazi/theme.toml", "pair", "pairs",
        (
            (r'(?m)^(\s*separator_open\s*=\s*")(.)(".*)$', "open"),
            (r'(?m)^(\s*separator_close\s*=\s*")(.)(".*)$', "close"),
        ),
    ),
    Target(
        "nvim", "nvim", "Neovim lualine section separators",
        "nvim/lua/zedro/plugins/ui/lualine.lua", "pair", "pairs",
        (
            (r'(?m)^(\s*section_separators\s*=\s*\{[^}\n]*right\s*=\s*")(.)("\s*\}.*)$', "open"),
            (r'(?m)^(\s*section_separators\s*=\s*\{[^}\n]*left\s*=\s*")(.)("\s*,[^}\n]*\}.*)$', "close"),
        ),
    ),
    # tmux: window-tab caps (inactive + active grouped) and pane-title caps
    Target(
        "tmux-windows", "tmux", "tmux window-tab caps (inactive + active)",
        ".tmux.conf", "pair", "pairs",
        ((
            r'(?m)^(set -ga window-status-(?:format|current-format) "\$\{zd_(?:tab_edge|cur_cap)\})(.)(")$',
            "alternating",
        ),),
        expected_slots=4,
    ),
    Target(
        "tmux-panes", "tmux", "tmux pane-title caps",
        ".tmux.conf", "pair", "pairs",
        (
            (r'(?m)^(setw -ga pane-border-format "\$\{zd_pane_cap\})(.)(")$', "alternating"),
            # decorative caps (flames, ice, pixels, ...) need one extra space
            # between the opening cap and the pane title
            (r'(?m)^(setw -ga pane-border-format "#\[bg=\$\{zd_surface\},fg=#\{[^\n]*?\},bold\])( *)(#P:")$', "pad"),
        ),
        expected_slots=3,
    ),
    # tmux: divider between window tabs (glyph + color); glyph slots allow ""
    # so the "none" choice can clear an icon without removing its spacing
    Target(
        "tmux-window-sep-glyph", "tmux", "tmux window separator glyph",
        ".tmux.conf", "glyph", "glyphs:separator",
        ((r'(?m)^(set -g window-status-separator "#\[fg=\$\{zd_\w+\},bold\] )(.*?)( ".*)$', "value"),),
    ),
    Target(
        "tmux-window-sep-color", "tmux", "tmux window separator color",
        ".tmux.conf", "value", "choices:colors",
        ((r'(?m)^(set -g window-status-separator "#\[fg=)(\$\{zd_\w+\}|default)(,bold\] .*")$', "value"),),
    ),
    # tmux: status-bar icons
    Target(
        "tmux-icon-session", "tmux", "tmux session icon",
        ".tmux.conf", "glyph", "glyphs:session",
        ((r'(?m)^(set -ga status-left "#\[bg=\$\{zd_surface\},fg=\$\{zd_green\},bold\] )(.*?)( #S ")$', "value"),),
    ),
    Target(
        "tmux-icon-active-window", "tmux", "tmux active-window icon",
        ".tmux.conf", "glyph", "glyphs:active-window",
        ((r'(?m)^(set -ga window-status-current-format "#\[range=window\|#\{window_index\},bg=\$\{zd_yellow\},fg=\$\{zd_surface\},bold\])(.*?)( #I:")$', "value"),),
    ),
    Target(
        "tmux-icon-date", "tmux", "tmux date icon",
        ".tmux.conf", "glyph", "glyphs:date",
        ((r'(?m)^(set -ga status-right "#\[bg=\$\{zd_surface\},fg=\$\{zd_yellow\},bold\] )(.*?)( ")$', "value"),),
    ),
    Target(
        "tmux-icon-clock", "tmux", "tmux clock icon",
        ".tmux.conf", "glyph", "glyphs:clock",
        # Date line has a leading space after bold]; clock line does not
        ((r'(?m)^(set -ga status-right "#\[bg=\$\{zd_surface\},fg=\$\{zd_yellow\},bold\])((?:\S[^"]*)?)( ")$', "value"),),
    ),
    Target(
        "tmux-icon-divider", "tmux", "tmux status-right divider",
        ".tmux.conf", "glyph", "glyphs:divider",
        ((r'(?m)^(set -ga status-right "#\[bg=\$\{zd_surface\},fg=\$\{zd_green\}, bold\])(.*?)(")$', "value"),),
        expected_slots=2,
    ),
    # tmux: alert markers, tab truncation ellipsis
    Target(
        "tmux-alerts", "tmux", "tmux job/pane alert symbols",
        ".tmux.conf", "alerts", "choices:alerts",
        (
            (r'(?m)^(zd_tab_alert=".*?\$\{zd_job_green\}\},)(.) ,', "ok"),
            (r'(?m)^(zd_tab_alert=".*?\$\{zd_job_red\}\},)(.) ,', "fail"),
            (r'(?m)^(zd_tab_alert=".*?\$\{zd_job_cyan\}\},)(.) ,', "bang"),
            (r'(?m)^(setw -ga pane-border-format ".*?#\{\?@pane_alert,)(.) ,\}', "pane_bang"),
        ),
    ),
    Target(
        "tmux-tab-ellipsis", "tmux", "tmux truncated-tab ellipsis",
        ".tmux.conf", "glyph", "glyphs:ellipsis",
        ((r'(?m)^(set -ga window-status-format ".*?/)([^/:"]*)(:window_name\} ")$', "value"),),
    ),
    # tmux: presentation values
    Target(
        "tmux-status-position", "tmux", "tmux status bar position",
        ".tmux.conf", "value", "choices:positions",
        ((r'(?m)^(set -g status-position\s+)([a-z]+)(.*)$', "value"),),
    ),
    Target(
        "tmux-status-justify", "tmux", "tmux window-tab justification",
        ".tmux.conf", "value", "choices:justifies",
        ((r'(?m)^(set -g status-justify\s+)([a-z]+)(.*)$', "value"),),
    ),
    Target(
        "tmux-pane-border-status", "tmux", "tmux pane-title border position",
        ".tmux.conf", "value", "choices:pane_border_status",
        ((r'(?m)^(setw -g pane-border-status\s+)([a-z]+)(.*)$', "value"),),
    ),
    Target(
        "tmux-pane-border-lines", "tmux", "tmux pane border line style",
        ".tmux.conf", "value", "choices:pane_border_lines",
        ((r'(?m)^(setw -g pane-border-lines\s+)([a-z]+)(.*)$', "value"),),
    ),
    Target(
        "tmux-status-lengths", "tmux", "tmux status-left / status-right lengths",
        ".tmux.conf", "lengths", "choices:lengths",
        (
            (r'(?m)^(set -g status-left-length\s+)([0-9]+)(.*)$', "left_len"),
            (r'(?m)^(set -g status-right-length\s+)([0-9]+)(.*)$', "right_len"),
        ),
    ),
)

PROGRAMS: dict[str, tuple[str, str]] = {
    "yazi": ("Yazi", "status bar separator_open / separator_close"),
    "nvim": ("Neovim", "lualine active section_separators"),
    "tmux": ("tmux", "window tabs, pane titles, status icons, alert symbols, and layout"),
}

OPTION_BY_NAME = {t.name: t for t in OPTIONS}
EXPECTED_SLOTS = {option.name: option.expected_slots for option in OPTIONS}


CONTROLS_TEXT = """\
zd-ui controls and CLI reference

Interactive workflow
  1. programs>  choose one or more tools (yazi, nvim, tmux)
  2. options>   choose settings for each selected tool
  3. value>     pick a value for each setting with a live ANSI preview
  4. review>  inspect the combined diff, then apply, add more, or cancel
     (tmux.conf auto-sources on apply when tmux changed)

  Revisiting options> (via Ctrl-B or review "more") adds to the staged
  settings; press Ctrl-X there to clear that program's staged options.

Review menu
  apply    write the combined diff (default)
  more     return to program selection with staged choices kept
  cancel   abort without writing; Esc does the same

Interactive keys (fzf)
  Tab / Shift-Tab  toggle an item in multi-select menus
  Ctrl-A / Ctrl-X  select all / deselect all
  Enter            confirm current menu
  Esc              cancel the entire run without writing anything
  Ctrl-B           back one menu (value -> options -> programs)
  Ctrl-G           jump straight to the program menu from any menu
  Ctrl-R           in options> re-pick staged values for selected options
  Ctrl-X           in options> clear staged options for this program
  Ctrl-D / Ctrl-U  page down / up in the value preview
  ?                toggle the preview pane

CLI commands
  make zd-ui / zd-ui.py            interactive picker (default)
  --controls                       show this reference
  --list                           list every option, current value, and choices
  --current                        print only current values
  --check                          validate catalogs and option slots
  --preview-program PROGRAM        show current settings for one tool
  --preview-option OPTION          preview one option's current rendering
  --preview-choice OPTION CHOICE   preview one choice
  --diff OPTION=CHOICE             print coloured combined diff (repeatable; OPTION CHOICE also works)
  --set OPTION=CHOICE              apply one or more choices (repeatable; sources tmux.conf)
  --plan FILE|-                    apply combined choices from JSON (object or [{option, choice}])
  --option OPTION                  preselect option(s) in interactive mode (repeatable)
  --no-apply                       show the combined diff without writing
  --no-reload                      skip tmux source-file after applying
  --help                           argparse flag summary

Examples
  make zd-ui ARGS='--no-apply'
  make zd-ui ARGS='--option tmux-windows --no-apply'
  python3 scripts/zd-ui/zd-ui.py --set tmux-status-position bottom
  python3 scripts/zd-ui/zd-ui.py --set tmux-status-position=bottom --set yazi=pixels-big
  python3 scripts/zd-ui/zd-ui.py --diff tmux-window-sep-glyph=separator-none --diff tmux-windows=rounded
  printf '{"tmux-status-position": "bottom", "yazi": "pixels-big"}' | zd-ui --plan -
"""


class UIEditorError(Exception):
    """Catalog or target state error."""


BACK = object()
"""Returned by a picker when the user presses Ctrl-B to go to the prior menu."""

TOOLS = object()
"""Returned by a picker when the user presses Ctrl-G to jump to the program menu."""

CLEAR = object()
"""Returned by the option picker when the user presses Ctrl-X to clear staged options."""

EXPECT_BACK = "ctrl-b"
EXPECT_REPICK = "ctrl-r"
EXPECT_TOOLS = "ctrl-g"
EXPECT_CLEAR = "ctrl-x"
EXPECT_KEYS = (EXPECT_BACK, EXPECT_REPICK, EXPECT_TOOLS, EXPECT_CLEAR)


@dataclass(frozen=True)
class Repick:
    """Ctrl-R in the option menu: clear staged values and re-pick these options."""

    names: tuple[str, ...]


def load_catalogs() -> dict:
    data = {}
    for key in ("pairs", "glyphs", "choices"):
        data[key] = json.loads((HERE / f"{key}.json").read_text(encoding="utf-8"))
    return data


def catalog_choices(option: Target, catalogs: dict) -> list[dict]:
    if option.catalog == "pairs":
        return catalogs["pairs"]["pairs"]
    kind, key = option.catalog.split(":", 1)
    if kind == "glyphs":
        return [g for g in catalogs["glyphs"]["glyphs"] if g["group"] == key]
    if kind == "choices":
        return catalogs["choices"][key]
    raise UIEditorError(f"unknown catalog {option.catalog!r}")


def find_choice(option: Target, choice_id: str, catalogs: dict) -> dict:
    for choice in catalog_choices(option, catalogs):
        if choice["id"] == choice_id:
            return choice
    raise UIEditorError(f"unknown choice {choice_id!r} for {option.name} (see --list)")


def choice_values(choice: dict, option: Target) -> dict[str, str]:
    if option.kind == "pair":
        values = {"open": as_glyph(choice["open"]), "close": as_glyph(choice["close"])}
        if option.name == "tmux-panes":
            values["pad"] = " " * (1 + int(choice.get("pane_pad", 0)))
        return values
    if option.kind == "lengths":
        return {"left_len": choice["left"], "right_len": choice["right"]}
    if option.kind == "alerts":
        return {"ok": choice["ok"], "fail": choice["fail"], "bang": choice["bang"], "pane_bang": choice["bang"]}
    return {"value": choice["char"] if option.kind == "glyph" else choice["value"]}


def slots_in_text(text: str, option: Target) -> list[tuple[int, int, str, str]]:
    found: list[tuple[int, int, str, str]] = []
    for pattern, role in option.slots:
        for idx, match in enumerate(re.finditer(pattern, text)):
            resolved = role if role != "alternating" else ("open" if idx % 2 == 0 else "close")
            found.append((*match.span(2), match.group(2), resolved))
    found.sort(key=lambda item: item[0])
    return found


def read_option(option: Target) -> str:
    path = ROOT / option.relpath
    if not path.is_file():
        raise UIEditorError(f"missing config file: {path}")
    return path.read_bytes().decode("utf-8")


def render_option(text: str, option: Target, values: dict[str, str]) -> str:
    out = text
    for start, end, _old, role in reversed(slots_in_text(text, option)):
        out = out[:start] + values[role] + out[end:]
    return out


def detect_option(option: Target, catalogs: dict) -> tuple[dict[str, str], dict | None]:
    """Return current slot values and the matching catalog choice (if any)."""
    slots = slots_in_text(read_option(option), option)
    if len(slots) != EXPECTED_SLOTS[option.name]:
        raise UIEditorError(f"{option.relpath} ({option.label}): expected {EXPECTED_SLOTS[option.name]} slots, found {len(slots)}")
    values: dict[str, str] = {}
    for _, _, glyph, role in slots:
        values[role] = glyph
    choices = catalog_choices(option, catalogs)
    for choice in choices:
        expected = {role: val for role, val in choice_values(choice, option).items() if role != "pad"}
        if all(values.get(role) == val for role, val in expected.items()):
            return values, choice
    return values, None


def detect_all(catalogs: dict, program: str | None = None) -> dict[str, dict | None]:
    return {
        option.name: detect_option(option, catalogs)[1]
        for option in OPTIONS
        if program is None or option.program == program
    }


def load_palette() -> dict[str, str]:
    try:
        data = tomllib.loads(PALETTE_PATH.read_text(encoding="utf-8"))
        return {**data.get("base", {}), **data.get("accent", {})}
    except (OSError, tomllib.TOMLDecodeError):
        return {
            "bg": "#282A36", "fg": "#F8F8F2", "selection": "#44475A", "comment": "#6272A4",
            "black": "#191A21", "surface": "#000000", "purple": "#8426FF", "yellow": "#F1FA8C",
            "green": "#34EB43", "red": "#FF5555", "orange": "#FFB86C", "cyan": "#8BE9FD",
        }


def load_config_colors() -> dict[str, str]:
    """Overlay exact tmux/yazi colors from the dotfiles onto the palette."""
    colors = load_palette()
    tmux = ROOT / ".tmux.conf"
    if tmux.is_file():
        for match in re.finditer(
            r"(?m)^zd_(surface|fg|green|yellow|purple|comment|cyan|red)='(#[0-9a-fA-F]{6})'$",
            tmux.read_text(encoding="utf-8"),
        ):
            colors[match.group(1)] = match.group(2)
    yazi = ROOT / "yazi" / "theme.toml"
    if yazi.is_file():
        match = re.search(r'(?m)^mode_normal\s*=\s*\{\s*bg\s*=\s*"([^"]+)"', yazi.read_text(encoding="utf-8"))
        if match:
            colors["yazi_mode"] = {"blue": "#0000FF", "red": "#FF0000", "green": "#00FF00"}.get(
                match.group(1), match.group(1) if match.group(1).startswith("#") else colors["purple"]
            )
    colors.setdefault("yazi_mode", "#0000FF")
    return colors


def rgb(hex_color: str) -> tuple[int, int, int]:
    h = hex_color.lstrip("#")
    return tuple(int(h[i : i + 2], 16) for i in (0, 2, 4)) if len(h) == 6 else (248, 248, 242)


def ansi(fg: str | None = None, bg: str | None = None, bold: bool = False) -> str:
    parts: list[str] = []
    if bold:
        parts.append("1")
    if fg:
        r, g, b = rgb(fg)
        parts.extend(("38", "2", str(r), str(g), str(b)))
    if bg:
        r, g, b = rgb(bg)
        parts.extend(("48", "2", str(r), str(g), str(b)))
    return f"\x1b[{';'.join(parts)}m" if parts else ""


def bubble(open_char: str, close_char: str, outer: str, seg: str, fg: str, label: str) -> str:
    return (
        ansi(fg=seg, bg=outer) + open_char
        + ansi(fg=fg, bg=seg) + label
        + ansi(fg=seg, bg=outer) + close_char
        + ansi(bg=outer) + " "
    )


def current_pair(option_name: str, catalogs: dict, staged: dict | None = None) -> dict:
    """Return the staged choice for an option if any, else the on-disk choice."""
    if staged and option_name in staged:
        return staged[option_name]
    values, choice = detect_option(OPTION_BY_NAME[option_name], catalogs)
    if choice:
        return choice
    # custom on-disk value: keep every slot and provide choice-shaped keys
    return {
        "id": "custom", "title": "custom", "literal": True,
        "open": values.get("open", ""), "close": values.get("close", ""),
        "char": values.get("value", ""), "value": values.get("value", ""),
    }


def as_glyph(value: str) -> str:
    """Accept either a hex codepoint (catalog) or a literal glyph."""
    if len(value) <= 6 and all(ch in "0123456789abcdefABCDEF" for ch in value):
        return chr(int(value, 16))
    return value


def pair_glyphs(choice: dict) -> tuple[str, str]:
    if choice.get("literal"):
        return choice.get("open", ""), choice.get("close", "")
    return as_glyph(choice["open"]), as_glyph(choice["close"])


def render_option_preview(
    option: Target, choice: dict, colors: dict[str, str], catalogs: dict, staged: dict | None = None,
) -> str:
    """Render a focused ANSI preview of the option with the candidate choice applied."""
    reset, p = "\x1b[0m", colors
    surface, bg, fg, black = p["surface"], p["bg"], p["fg"], p["black"]
    purple, yellow, green, red, sel = p["purple"], p["yellow"], p["green"], p["red"], p["selection"]
    win = pair_glyphs(current_pair("tmux-windows", catalogs, staged))
    pane = pair_glyphs(current_pair("tmux-panes", catalogs, staged))

    def tab(o: str, c: str, seg: str, text: str, text_fg: str) -> str:
        return bubble(o, c, surface, seg, text_fg, text)

    lines = [
        f"{ansi(fg=purple, bold=True)}{option.label}{reset}  "
        f"{ansi(fg=p['comment'])}· {option.name} · {choice['id']}{reset}",
        f"  {ansi(fg=p['cyan'])}choice{reset}  {ansi(fg=fg, bg=surface)}{choice_title(choice)}{reset}",
        "",
    ]

    if option.kind == "pair":
        o, c = pair_glyphs(choice)
    if option.name == "yazi":
        lines.append("  " + bubble(o, c, surface, p["yazi_mode"], "#FFFFFF", " NORMAL ")
                     + ansi(fg=fg, bg=surface) + "  ~/.dotfiles  " + reset)
    elif option.name == "nvim":
        lines.append("  " + bubble(o, c, bg, purple, black, " NORMAL ")
                     + ansi(fg=fg, bg=sel) + " main "
                     + bubble(o, c, sel, bg, fg, "  ~/.dotfiles  ") + reset)
    elif option.name in ("tmux-windows", "tmux-panes"):
        if option.name == "tmux-windows":
            lines.append("  " + tab(o, c, purple, " 1:zsh ", yellow)
                         + tab(o, c, yellow, " 2:nvim ", black) + reset
                         + f"  {ansi(fg=p['comment'])}inactive + active grouped{reset}")
        else:
            pad = " " * (1 + int(choice.get("pane_pad", 0)))
            lines.append("  " + tab(o, c, green, pad + "1:zsh ", black)
                         + tab(o, c, yellow, pad + "2:nvim* ", black) + reset)
    elif option.name in ("tmux-window-sep-glyph", "tmux-window-sep-color"):
        glyph = current_pair("tmux-window-sep-glyph", catalogs, staged).get("char", "") if option.name == "tmux-window-sep-color" else choice["char"]
        color_tok = current_pair("tmux-window-sep-color", catalogs, staged).get("value", "") if option.name == "tmux-window-sep-glyph" else choice["value"]
        color = next((c["color"] for c in catalog_choices(OPTION_BY_NAME["tmux-window-sep-color"], catalogs) if c.get("value") == color_tok), green)
        sep = ansi(fg=color or green, bg=surface, bold=True) + glyph + reset
        lines.append("  " + tab(*win, purple, " 1:zsh ", yellow) + " "
                     + sep + " " + tab(*win, yellow, " 2:nvim ", black))
    elif option.name == "tmux-icon-session":
        lines.append("  " + ansi(fg=green, bg=surface, bold=True) + choice["char"] + " #S "
                     + ansi(fg=yellow, bg=surface, bold=True) + "@"
                     + ansi(fg=purple, bg=surface, bold=True) + " hostname " + reset)
    elif option.name == "tmux-icon-active-window":
        lines.append("  " + tab(*win, purple, " 1:zsh ", yellow)
                     + tab(*win, yellow, (f" {choice['char']}" if choice["char"] else "") + " 2:nvim ", black) + reset)
    elif option.name in ("tmux-icon-date", "tmux-icon-clock", "tmux-icon-divider"):
        d = choice["char"] if option.name == "tmux-icon-date" else current_pair("tmux-icon-date", catalogs, staged).get("char", "")
        k = choice["char"] if option.name == "tmux-icon-clock" else current_pair("tmux-icon-clock", catalogs, staged).get("char", "")
        s = choice["char"] if option.name == "tmux-icon-divider" else current_pair("tmux-icon-divider", catalogs, staged).get("char", "")
        lines.append("  " + ansi(fg=yellow, bg=surface, bold=True) + f" {d} " + ansi(fg=green, bg=surface, bold=True)
                     + " 2027-01-02 " + ansi(fg=yellow, bg=surface, bold=True) + f"{k} "
                     + ansi(fg=green, bg=surface, bold=True) + "11:30"
                     + ansi(fg=green, bg=surface, bold=True) + (f"{s} " if s else "")
                     + ansi(fg=fg, bg=surface, bold=True) + " zedro " + reset)
    elif option.name == "tmux-alerts":
        lines.append("  " + tab(*win, purple, f" {choice['ok']} 1:zsh ", yellow)
                     + tab(*win, red, f" {choice['fail']} 2:nvim ", black)
                     + tab(*win, yellow, f" {choice['bang']} 3:dev ", black) + reset)
        lines.append("  " + ansi(fg=p["comment"]) + "pane alert marker: "
                     + ansi(fg=p["cyan"]) + choice["bang"] + " " + reset
                     + ansi(fg=p["comment"]) + "#{pane_current_command}" + reset)
    elif option.name == "tmux-tab-ellipsis":
        lines.append("  " + tab(*win, purple, f" 1:very-long-project{choice['char']} ", yellow)
                     + tab(*win, yellow, " 2:nvim ", black) + reset)
    elif option.name == "tmux-status-position":
        bar = ansi(fg=green, bg=purple, bold=True) + "  session  " + ansi(fg=black, bg=yellow, bold=True) + " 1:nvim " + ansi(bg=surface) + " " * 32 + reset
        body = ansi(fg=purple, bg=surface) + "│ " + ansi(fg=fg, bg=surface) + "pane content" + reset
        lines.extend([f"  {ansi(fg=p['comment'])}top status bar{reset}", "  " + bar] if choice["value"] == "top" else ["  " + body])
        lines.extend([f"  {ansi(fg=p['comment'])}pane content{reset}", "  " + body] if choice["value"] == "top" else [f"  {ansi(fg=p['comment'])}bottom status bar{reset}", "  " + bar])
    elif option.name == "tmux-status-justify":
        left = ansi(fg=green, bg=surface, bold=True) + "  session " + reset
        right = ansi(fg=yellow, bg=surface, bold=True) + " 11:30 " + reset
        tabs = tab(*win, purple, " 1:zsh ", yellow) + tab(*win, yellow, " 2:nvim ", black)
        pad = " " * 10
        if choice["value"] == "left":
            row = left + tabs + pad + right
        elif choice["value"] == "right":
            row = left + pad + tabs + right
        else:
            row = left + "  " + tabs + "  " + right
        lines.append("  " + row + reset)
    elif option.name == "tmux-pane-border-status":
        title = " " + tab(*pane, green, " 1:zsh ", black)
        body = ansi(fg=purple, bg=surface) + "║" + ansi(fg=fg, bg=surface) + "  pane content  " + ansi(fg=purple, bg=surface) + "║" + reset
        if choice["value"] == "top":
            lines.extend([f"  {ansi(fg=p['comment'])}pane border (top){reset}", "  " + title + reset, "  " + body])
        elif choice["value"] == "bottom":
            lines.extend(["  " + body, f"  {ansi(fg=p['comment'])}pane border (bottom){reset}", "  " + title + reset])
        else:
            lines.extend([f"  {ansi(fg=p['comment'])}pane border hidden{reset}", "  " + body])
    elif option.name == "tmux-pane-border-lines":
        styles = {"double": "═════", "single": "─────", "rounded": "╭────╮", "heavy": "━━━━━", "plain": "┄┄┄┄┄"}
        line = styles.get(choice["value"], "─────")
        lines.append("  " + ansi(fg=purple, bg=surface, bold=True) + line + reset)
        lines.append("  " + tab(*pane, green, " 1:zsh ", black) + reset)
        lines.append("  " + ansi(fg=purple, bg=surface, bold=True) + line + reset)
    elif option.name == "tmux-status-lengths":
        left_n, right_n = int(choice["left"]), int(choice["right"])
        lines.append("  " + ansi(fg=green, bg=surface, bold=True) + "  session hostname " + "·" * max(0, left_n - 20)
                     + ansi(fg=yellow, bg=surface, bold=True) + " " * 20 + "󰅐 11:30 " + "·" * max(0, right_n - 11) + reset)
        lines.append(f"  {ansi(fg=p['comment'])}status-left-length={left_n} · status-right-length={right_n}{reset}")

    lines.extend([
        "",
        f"  {ansi(fg=p['comment'], bg=surface)}Enter selects · Ctrl-B back · Ctrl-G tools · Esc cancels · tmux.conf auto-sources on apply{reset}",
    ])
    return "\n".join(lines) + "\n"


def snapshot_configs() -> dict[str, str]:
    """Snapshot on-disk option configs before an interactive session."""
    seen: dict[str, str] = {}
    for option in OPTIONS:
        if option.relpath not in seen:
            seen[option.relpath] = read_option(option)
    return seen


def check_no_drift(snapshot: dict[str, str]) -> None:
    """Refuse to apply if a config file changed since the session started."""
    for relpath, before in snapshot.items():
        current = (ROOT / relpath).read_bytes().decode("utf-8")
        if current != before:
            raise UIEditorError(
                f"{relpath} changed during the session; restart zd-ui to avoid overwriting it"
            )


def plan_selections(selections: list[tuple[Target, dict]], catalogs: dict) -> dict[str, tuple[str, str]]:
    """Compute (before, after) per file, chaining options that share a file."""
    before: dict[str, str] = {}
    after: dict[str, str] = {}
    for option, choice in selections:
        rel = option.relpath
        if rel not in before:
            before[rel] = read_option(option)
            after[rel] = before[rel]
        after[rel] = render_option(after[rel], option, choice_values(choice, option))
    return {rel: (before[rel], text) for rel, text in after.items()}


def format_diff(plan: dict[str, tuple[str, str]], colored: bool = False, colors: dict[str, str] | None = None) -> str:
    p = colors or load_config_colors()
    reset = "\x1b[0m" if colored else ""
    chunks: list[str] = []
    for relpath, (before, after) in plan.items():
        if before == after:
            continue
        lines = difflib.unified_diff(
            before.splitlines(keepends=True), after.splitlines(keepends=True),
            fromfile=f"a/{relpath}", tofile=f"b/{relpath}",
        )
        if colored:
            lines = (
                (ansi(fg=p["cyan"], bold=True) + line + reset) if line.startswith(("---", "+++"))
                else (ansi(fg=p["green"]) + line + reset) if line.startswith("+")
                else (ansi(fg=p["red"]) + line + reset) if line.startswith("-")
                else (ansi(fg=p["comment"]) + line + reset) if line.startswith("@@")
                else line
                for line in lines
            )
        chunks.extend(lines)
    return "".join(chunks)


STAGED_ENV = "ZD_UI_STAGED"


def parse_pair_args(entries: list[list[str]], catalogs: dict) -> list[tuple[Target, dict]]:
    """Parse repeatable OPTION=CHOICE (or legacy OPTION CHOICE) arguments."""
    pairs: list[tuple[Target, dict]] = []
    for entry in entries:
        if all("=" in token for token in entry):
            tokens = [token.split("=", 1) for token in entry]
        elif len(entry) == 2:
            tokens = [(entry[0], entry[1])]
        else:
            raise UIEditorError(f"expected OPTION=CHOICE or OPTION CHOICE, got {' '.join(entry)!r}")
        for name, cid in tokens:
            option = OPTION_BY_NAME.get(name)
            if not option:
                raise UIEditorError(f"unknown option: {name!r}")
            pairs.append((option, find_choice(option, cid, catalogs)))
    return pairs


def load_plan_pairs(path: str, catalogs: dict) -> list[tuple[Target, dict]]:
    """Load a JSON plan as an option->choice object or a list of pairs."""
    text = sys.stdin.read() if path == "-" else Path(path).read_text(encoding="utf-8")
    try:
        data = json.loads(text)
    except ValueError as exc:
        raise UIEditorError(f"invalid plan JSON: {exc}") from exc
    if isinstance(data, dict):
        items = list(data.items())
    elif isinstance(data, list):
        items = []
        for entry in data:
            if isinstance(entry, dict) and "option" in entry and "choice" in entry:
                items.append((entry["option"], entry["choice"]))
            elif isinstance(entry, (list, tuple)) and len(entry) == 2:
                items.append((entry[0], entry[1]))
            else:
                raise UIEditorError("plan entries must be {option, choice} objects or [option, choice] pairs")
    else:
        raise UIEditorError("plan must be a JSON object or array")
    return parse_pair_args([[str(name), str(cid)] for name, cid in items], catalogs)


def fzf_env(staged: dict | None = None) -> dict[str, str]:
    env = os.environ.copy()
    env.setdefault("FZF_DEFAULT_OPTS_FILE", str(ROOT / "fzf" / "fzf.conf"))
    if staged:
        env[STAGED_ENV] = json.dumps({
            name: choice["id"] for name, choice in staged.items() if "id" in choice
        })
    else:
        env.pop(STAGED_ENV, None)
    return env


def staged_from_env(catalogs: dict) -> dict[str, dict]:
    """Resolve the staged choice IDs passed to fzf preview subprocesses."""
    raw = os.environ.get(STAGED_ENV)
    if not raw:
        return {}
    try:
        ids = json.loads(raw)
        if not isinstance(ids, dict):
            return {}
    except (ValueError, TypeError):
        return {}
    resolved = {}
    for name, cid in ids.items():
        option = OPTION_BY_NAME.get(name)
        if option is None or not isinstance(cid, str):
            continue
        try:
            resolved[name] = find_choice(option, cid, catalogs)
        except UIEditorError:
            continue
    return resolved


def require_fzf() -> str:
    fzf = shutil.which("fzf")
    if not fzf:
        raise UIEditorError("fzf is required for interactive preview")
    return fzf


def run_fzf(args: list[str], text: str, staged: dict | None = None) -> tuple[int, str]:
    proc = subprocess.run(
        [require_fzf(), *args], input=text, text=True, encoding="utf-8",
        stdout=subprocess.PIPE, env=fzf_env(staged),
    )
    return proc.returncode, proc.stdout


def parse_expect(out: str) -> tuple[str, list[str]]:
    """Split fzf --expect output into (expected key, selected lines).

    Real fzf prints the expect key (or an empty line on Enter) before the
    selected lines. Fzf stubs without the sentinel line still parse as Enter,
    keeping non-interactive callers and tests compatible.
    """
    lines = out.splitlines()
    if lines and lines[0] in EXPECT_KEYS:
        return lines[0], lines[1:]
    if lines and lines[0] == "":
        return "", lines[1:]
    return "", lines


def preview_cmd(*args: str) -> str:
    return " ".join(
        part if part == "{1}" else shlex.quote(part)
        for part in (sys.executable, str(SCRIPT), *args)
    )


def choice_title(choice: dict) -> str:
    return choice.get("title") or choice.get("name") or choice["id"]


def choice_label(choice: dict, option: Target) -> str:
    if option.kind == "pair":
        return as_glyph(choice["open"]) + as_glyph(choice["close"])
    if option.kind == "glyph":
        return choice["char"] or "(none)"
    if option.kind == "alerts":
        return f"{choice['ok']}/{choice['fail']}/{choice['bang']}"
    if option.kind == "lengths":
        return f"{choice['left']}/{choice['right']}"
    return str(choice["value"])


def make_choice_input(option: Target, choices: list[dict], current_id: str | None, colors: dict) -> str:
    reset = "\x1b[0m"
    lines = []
    for choice in choices:
        current = choice["id"] == current_id
        mark = f"{ansi(fg=colors['green'], bold=True)}●{reset}" if current else " "
        title = f"{ansi(fg=colors['purple'] if current else colors['fg'], bold=current)}{choice_title(choice)}{reset}"
        swatch = (
            ansi(fg=colors["purple"], bg=colors["surface"])
            + (choice["open"] + choice["close"] if option.kind == "pair" else choice_label(choice, option))
            + reset
        )
        lines.append(f"{choice['id']}\t{mark} {title}\t{swatch}  {ansi(fg=colors['comment'])}{choice['id']}{reset}")
    return "\n".join(lines) + "\n"


def make_program_input(catalogs: dict, colors: dict, staged: dict | None = None) -> str:
    reset = "\x1b[0m"
    current = detect_all(catalogs)
    staged = staged or {}
    lines = []
    for program, (title, desc) in PROGRAMS.items():
        options = [o for o in OPTIONS if o.program == program]
        marks = " ".join(
            ansi(fg=colors["purple"], bg=colors["surface"]) + choice_label(current[o.name], o) + reset
            if current[o.name] else ""
            for o in options[:4]
        )
        staged_count = sum(1 for o in options if o.name in staged)
        badge = f"{ansi(fg=colors['green'], bold=True)}{staged_count} staged{reset}  " if staged_count else ""
        lines.append(
            f"{program}\t{ansi(fg=colors['fg'], bold=True)}{title}{reset}  "
            f"{ansi(fg=colors['comment'])}{desc}{reset}\t{marks}  "
            f"{badge}{ansi(fg=colors['green'])}{len(options)} options{reset}"
        )
    return "\n".join(lines) + "\n"


def make_option_input(program: str, catalogs: dict, colors: dict, staged: dict | None = None) -> str:
    reset = "\x1b[0m"
    current = detect_all(catalogs, program)
    staged = staged or {}
    return "\n".join(
        f"{o.name}\t{ansi(fg=colors['green'], bold=True)}✓{reset} "
        f"{ansi(fg=colors['fg'], bold=True)}{o.label}{reset}  "
        f"{ansi(fg=colors['comment'])}{o.kind}{reset}\t"
        f"{ansi(fg=colors['cyan'])}{choice_label(current[o.name], o) if current[o.name] else 'custom'}{reset}"
        if o.name in staged else
        f"{o.name}\t{ansi(fg=colors['fg'], bold=True)}{o.label}{reset}  "
        f"{ansi(fg=colors['comment'])}{o.kind}{reset}\t"
        f"{ansi(fg=colors['cyan'])}{choice_label(current[o.name], o) if current[o.name] else 'custom'}{reset}"
        for o in OPTIONS if o.program == program
    ) + "\n"


def pick_programs(catalogs: dict, staged: dict | None = None) -> list[str] | None:
    colors = load_config_colors()
    rc, out = run_fzf(
        [
            "--multi", "--ansi", "--reverse", "--height=~60%",
            "--delimiter=\t", "--with-nth=2,3", "--prompt=programs> ",
            "--header=Step 1: choose programs · Tab toggles · Ctrl-A all · Enter continues · Esc cancels",
            "--preview=" + preview_cmd("--preview-program", "{1}"),
            "--preview-window=right:55%:wrap",
            "--bind=ctrl-a:select-all,ctrl-x:deselect-all,?:toggle-preview",
        ],
        make_program_input(catalogs, colors, staged),
        staged=staged,
    )
    if rc == 130:
        return None
    if rc != 0:
        raise UIEditorError(f"fzf exited with {rc}")
    return [line.split("\t")[0] for line in out.splitlines() if line.strip()]


def pick_options(program: str, catalogs: dict, staged: dict | None = None) -> list[str] | Repick | object | None:
    options = [o for o in OPTIONS if o.program == program]
    if len(options) == 1:
        return [options[0].name]
    colors = load_config_colors()
    rc, out = run_fzf(
        [
            "--multi", "--ansi", "--reverse", "--height=~70%",
            "--delimiter=\t", "--with-nth=2,3", "--prompt=options> ",
            f"--header=Step 2 ({program}): choose options · Tab toggles · Ctrl-A all · Ctrl-X clear · Ctrl-R re-pick · Ctrl-B back · Ctrl-G tools · Enter continues · Esc cancels",
            "--preview=" + preview_cmd("--preview-option", "{1}"),
            "--preview-window=right:55%:wrap",
            "--bind=ctrl-a:select-all,ctrl-x:deselect-all,?:toggle-preview",
            f"--expect={EXPECT_BACK},{EXPECT_REPICK},{EXPECT_TOOLS},{EXPECT_CLEAR}",
        ],
        make_option_input(program, catalogs, colors, staged),
        staged=staged,
    )
    if rc == 130:
        return None
    if rc != 0:
        raise UIEditorError(f"fzf exited with {rc}")
    key, lines = parse_expect(out)
    names = tuple(line.split("\t")[0] for line in lines if line.strip())
    if key == EXPECT_BACK:
        return BACK
    if key == EXPECT_REPICK:
        return Repick(names)
    if key == EXPECT_TOOLS:
        return TOOLS
    if key == EXPECT_CLEAR:
        return CLEAR
    return list(names)


def pick_choice(
    option: Target, catalogs: dict, step: int, total: int, staged: dict | None = None,
    allow_navigation: bool = True,
) -> dict | object | None:
    choices = catalog_choices(option, catalogs)
    colors = load_config_colors()
    staged = staged or {}
    current = staged.get(option.name) or detect_option(option, catalogs)[1]
    nav_hint = " · Ctrl-B back · Ctrl-G tools" if allow_navigation else ""
    args = [
        "--ansi", "--reverse", "--cycle", "--height=~90%",
        "--delimiter=\t", "--with-nth=2,3", "--prompt=value> ",
        f"--header=Step 3 ({step}/{total}): {option.label} · ↑/↓ with live preview · Enter selects{nav_hint} · Esc cancels",
        "--preview=" + preview_cmd("--preview-choice", option.name, "{1}"),
        "--preview-window=right:62%:wrap",
        "--bind=ctrl-d:preview-page-down,ctrl-u:preview-page-up,?:toggle-preview",
    ]
    if allow_navigation:
        args.append(f"--expect={EXPECT_BACK},{EXPECT_TOOLS}")
    rc, out = run_fzf(
        args,
        make_choice_input(option, choices, current["id"] if current else None, colors),
        staged=staged,
    )
    if rc == 130:
        return None
    if rc != 0:
        raise UIEditorError(f"fzf exited with {rc}")
    key, lines = parse_expect(out)
    if key == EXPECT_BACK:
        return BACK
    if key == EXPECT_TOOLS:
        return TOOLS
    cid = lines[0].split("\t")[0] if lines and lines[0].strip() else ""
    return find_choice(option, cid, catalogs) if cid else None


def preview_program(program: str, catalogs: dict, colors: dict, staged: dict | None = None) -> str:
    reset = "\x1b[0m"
    title, desc = PROGRAMS[program]
    current = detect_all(catalogs, program)
    for name, choice in (staged or {}).items():
        if name in current:
            current[name] = choice
    lines = [f"{ansi(fg=colors['purple'], bold=True)}{title}{reset}  {ansi(fg=colors['comment'])}{desc}{reset}", ""]
    for option in OPTIONS:
        if option.program != program:
            continue
        choice = current[option.name]
        lines.append(
            f"  {ansi(fg=colors['cyan'])}{option.name:<24}{reset}"
            f"{ansi(fg=colors['fg'], bg=colors['surface'])}{choice_label(choice, option) if choice else 'custom'}{reset}  "
            f"{choice_title(choice) if choice else 'custom'}"
        )
    return "\n".join(lines) + "\n"


def pick_review(diff: str, count: int, allow_more: bool = True) -> str | None:
    """Review the combined diff and choose apply / more / cancel (Esc = None)."""
    with tempfile.NamedTemporaryFile(
        "w", suffix=".diff", prefix="zd-ui-review-", encoding="utf-8", delete=False,
    ) as handle:
        handle.write(diff if diff else "no changes\n")
        path = handle.name
    try:
        choices = "apply\tApply staged changes\n"
        if allow_more:
            choices += "more\tAdd or change more settings\n"
        choices += "cancel\tCancel without writing\n"
        rc, out = run_fzf(
            [
                "--ansi", "--reverse", "--height=~85%",
                "--delimiter=\t", "--with-nth=2", "--prompt=review> ",
                f"--header=Review: combined diff ({count} setting(s)) · Enter confirms · Esc cancels",
                f"--preview=cat {shlex.quote(path)}",
                "--preview-window=right:65%:wrap",
            ],
            choices,
        )
    finally:
        os.unlink(path)
    if rc == 130:
        return None
    if rc != 0:
        raise UIEditorError(f"fzf exited with {rc}")
    return out.splitlines()[0].split("\t")[0] if out.strip() else "apply"


def _collect_selections(
    catalogs: dict, preselected_options: list[str] | None, staged: dict[str, dict],
) -> dict[str, dict] | None:
    """Run one selection round; return staged choices or None when cancelled."""
    if preselected_options:
        queue = list(dict.fromkeys(preselected_options))
        for idx, name in enumerate(queue, start=1):
            choice = pick_choice(OPTION_BY_NAME[name], catalogs, idx, len(queue), staged, allow_navigation=False)
            if choice is None:
                return None
            staged[name] = choice
        return staged

    programs: list[str] = []
    selected_options: dict[str, list[str]] = {}
    for name in staged:
        selected_options.setdefault(OPTION_BY_NAME[name].program, []).append(name)
    dirty_programs: set[str] = set()
    dirty_values: list[str] = []
    completed_in_round = 0
    show_programs = True
    while True:
        if show_programs:
            picked = pick_programs(catalogs, staged)
            if picked is None:
                return None
            old_programs, programs = set(programs), picked
            new_programs = set(programs)
            show_programs = False
            for program in old_programs - new_programs:
                selected_options.pop(program, None)
            staged = {
                name: choice for name, choice in staged.items()
                if OPTION_BY_NAME[name].program in new_programs
            }
            dirty_values = [
                name for name in dirty_values
                if OPTION_BY_NAME[name].program in new_programs
            ]
            for program in new_programs - old_programs:
                selected_options.setdefault(program, [])
                dirty_programs.add(program)
            dirty_programs.intersection_update(new_programs)
            continue
        if dirty_programs:
            program = next(p for p in programs if p in dirty_programs)
            dirty_programs.remove(program)
            chosen = pick_options(program, catalogs, staged)
            if chosen is BACK or chosen is TOOLS:
                dirty_programs.add(program)
                show_programs = True
                continue
            if chosen is None:
                return None
            if chosen is CLEAR:
                for name in selected_options.get(program, []):
                    staged.pop(name, None)
                selected_options[program] = []
                dirty_values = [
                    name for name in dirty_values
                    if OPTION_BY_NAME[name].program != program
                ]
                dirty_programs.add(program)
                continue
            if isinstance(chosen, Repick):
                program_options = [o.name for o in OPTIONS if o.program == program]
                names = chosen.names if chosen.names else tuple(selected_options.get(program) or program_options)
                for name in names:
                    staged.pop(name, None)
                repicked = [name for name in program_options if name in names]
                selected_options[program] = [
                    name for name in program_options
                    if name in repicked or name in selected_options.get(program, [])
                ]
                dirty_values = [
                    name for name in dirty_values
                    if name not in repicked and name not in staged
                ]
                dirty_values = repicked + dirty_values
                continue
            # Revisiting an option menu adds to existing selections: fzf cannot
            # pre-check previously staged rows, so replacing would silently drop
            # them. Ctrl-X provides an explicit clear.
            program_options = [o.name for o in OPTIONS if o.program == program]
            old = selected_options.get(program, [])
            new = [name for name in program_options if name in chosen or name in old]
            selected_options[program] = new
            dirty_values.extend(
                name for name in new
                if name not in old and name not in dirty_values and name not in staged
            )
            continue
        if dirty_values:
            name = dirty_values[0]
            choice = pick_choice(
                OPTION_BY_NAME[name], catalogs,
                step=completed_in_round + 1,
                total=completed_in_round + len(dirty_values),
                staged=staged,
            )
            if choice is TOOLS:
                show_programs = True
                continue
            if choice is BACK:
                program = OPTION_BY_NAME[name].program
                if sum(1 for o in OPTIONS if o.program == program) > 1:
                    dirty_programs.add(program)
                else:
                    show_programs = True
                continue
            if choice is None:
                return None
            staged[name] = choice
            completed_in_round += 1
            dirty_values.pop(0)
            continue
        break
    active = {name for program in programs for name in selected_options.get(program, [])}
    return {name: choice for name, choice in staged.items() if name in active}


def interactive(catalogs: dict, preselected_options: list[str] | None, apply: bool, reload: bool) -> int:
    snapshot = snapshot_configs()
    staged: dict[str, dict] = {}
    while True:
        picked = _collect_selections(catalogs, preselected_options, staged)
        if picked is None:
            return 0
        staged = picked
        selections = [(OPTION_BY_NAME[name], choice) for name, choice in staged.items()]
        plan = plan_selections(selections, catalogs)
        diff = format_diff(plan)
        if not apply:
            sys.stdout.write(diff if diff else "no changes\n")
            return 0
        if not diff:
            sys.stdout.write("no changes\n")
            return 0
        decision = pick_review(diff, len(selections), allow_more=not preselected_options)
        if decision in (None, "cancel"):
            return 0
        if decision == "more":
            continue
        check_no_drift(snapshot)
        sys.stdout.write(diff)
        return write_plan(plan, reload=reload)


def reload_tmux() -> tuple[bool, str]:
    if not shutil.which("tmux"):
        return False, "tmux not found"
    result = subprocess.run(["tmux", "source-file", str(ROOT / ".tmux.conf")], capture_output=True, text=True)
    if result.returncode != 0:
        return False, (result.stderr or result.stdout).strip() or f"exit {result.returncode}"
    return True, "reloaded tmux (source-file ~/.dotfiles/.tmux.conf)"


def write_plan(plan: dict[str, tuple[str, str]], reload: bool = True) -> int:
    changed = [rel for rel, (before, after) in plan.items() if before != after]
    if not changed:
        print("no config files needed changes")
        return 0
    # Stage every file in its target directory first, then replace atomically so
    # a write failure cannot leave a mixture of old and new configs.
    staged_files: list[tuple[Path, Path]] = []
    try:
        for relpath in changed:
            dest = ROOT / relpath
            with tempfile.NamedTemporaryFile(
                "wb", dir=dest.parent, prefix=dest.name + ".", delete=False,
            ) as handle:
                handle.write(plan[relpath][1].encode("utf-8"))
                staged_files.append((Path(handle.name), dest))
        for tmp, dest in staged_files:
            os.replace(tmp, dest)
        staged_files.clear()
    finally:
        for tmp, _ in staged_files:
            tmp.unlink(missing_ok=True)
    for relpath in changed:
        print(f"updated {relpath}")
    if reload and ".tmux.conf" in changed:
        ok, message = reload_tmux()
        print(message if ok else f"tmux reload skipped: {message}", file=sys.stdout if ok else sys.stderr)
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="Run --controls for the full keybinding and CLI reference.",
    )
    action = parser.add_mutually_exclusive_group()
    action.add_argument("--controls", action="store_true", help="show interactive keys and CLI commands")
    action.add_argument("--list", action="store_true", help="list all options with current values and available choices")
    action.add_argument("--current", action="store_true", help="show current value of every option")
    action.add_argument("--check", action="store_true", help="validate catalogs and all option slots")
    action.add_argument("--preview-program", metavar="PROGRAM", help="print current settings for a program")
    action.add_argument("--preview-option", metavar="OPTION", help="print current rendered preview for an option")
    action.add_argument("--preview-choice", nargs=2, metavar=("OPTION", "CHOICE"), help="print focused preview for a choice")
    action.add_argument("--diff", action="append", nargs="+", metavar=("OPTION", "CHOICE"),
                        help="print coloured combined diff (repeatable OPTION=CHOICE or OPTION CHOICE)")
    action.add_argument("--set", action="append", nargs="+", metavar=("OPTION", "CHOICE"),
                        help="apply one or more choices (repeatable OPTION=CHOICE or OPTION CHOICE)")
    action.add_argument("--plan", metavar="FILE|-", help="apply combined choices from JSON (object or [{option, choice}])")
    parser.add_argument("--no-apply", action="store_true", help="browse interactively without writing")
    parser.add_argument("--no-reload", action="store_true", help="do not run tmux source-file after applying")
    parser.add_argument("--option", action="append", choices=[o.name for o in OPTIONS], help="preselect option(s) in interactive mode")
    args = parser.parse_args()

    try:
        if args.controls:
            sys.stdout.write(CONTROLS_TEXT)
            return 0
        catalogs = load_catalogs()
        staged = staged_from_env(catalogs)
        colors = load_config_colors()
        current = detect_all(catalogs)
        if args.list:
            for program, (title, _) in PROGRAMS.items():
                print(f"{title}:")
                for option in OPTIONS:
                    if option.program != program:
                        continue
                    choice = current[option.name]
                    label = choice.get("title", choice.get("name", choice["id"])) if choice else "custom"
                    print(f"  {option.name:<24} {choice_label(choice, option) if choice else 'custom':<14} {label}")
                if program in ("yazi", "nvim"):
                    print(f"    choices: {', '.join(c['id'] for c in catalog_choices(OPTIONS[0], catalogs))}")
                elif program == "tmux":
                    for key in ("colors", "alerts", "lengths"):
                        print(f"    {key}: {', '.join(c['id'] for c in catalogs['choices'][key])}")
                    for group in dict.fromkeys(g["group"] for g in catalogs["glyphs"]["glyphs"]):
                        opt = next((o for o in OPTIONS if o.catalog == f"glyphs:{group}"), None)
                        if opt:
                            print(f"    glyphs:{group}: {', '.join(c.get('code') or 'none' for c in catalog_choices(opt, catalogs))}")
                print()
            return 0
        if args.current:
            for option in OPTIONS:
                choice = current[option.name]
                print(f"{option.name:<24} {choice['id'] if choice else 'custom':<20} "
                      f"{choice_label(choice, option) if choice else 'custom'}")
            return 0
        if args.check:
            version = catalogs["pairs"]["nerd_fonts_version"]
            print(f"catalogs ok ({len(catalogs['pairs']['pairs'])} pairs, "
                  f"{len(catalogs['glyphs']['glyphs'])} glyphs, Nerd Font {version})")
            for option in OPTIONS:
                choice = current[option.name]
                print(f"  {option.name:<24} {choice['id'] if choice else 'custom':<20} "
                      f"{choice_label(choice, option) if choice else 'custom'}")
            return 0
        if args.preview_program:
            if args.preview_program not in PROGRAMS:
                raise UIEditorError(f"unknown program: {args.preview_program!r}")
            sys.stdout.write(preview_program(args.preview_program, catalogs, colors, staged))
            return 0
        if args.preview_option:
            option = OPTION_BY_NAME.get(args.preview_option)
            if not option:
                raise UIEditorError(f"unknown option: {args.preview_option!r}")
            choice = staged.get(option.name) or current[option.name] or {
                "id": "custom", "title": "custom", "literal": True,
                "char": "", "value": "", "open": "", "close": "",
                **{k: v for k, v in detect_option(option, catalogs)[0].items()},
            }
            sys.stdout.write(render_option_preview(option, choice, colors, catalogs, staged))
            return 0
        if args.preview_choice:
            name, cid = args.preview_choice
            option = OPTION_BY_NAME.get(name)
            if not option:
                raise UIEditorError(f"unknown option: {name!r}")
            sys.stdout.write(
                render_option_preview(option, find_choice(option, cid, catalogs), colors, catalogs, staged)
            )
            return 0
        if args.diff:
            pairs = parse_pair_args(args.diff, catalogs)
            plan = plan_selections(pairs, catalogs)
            sys.stdout.write(format_diff(plan, colored=True, colors=colors) or "no changes\n")
            return 0
        if args.set or args.plan:
            pairs = parse_pair_args(args.set, catalogs) if args.set else load_plan_pairs(args.plan, catalogs)
            plan = plan_selections(pairs, catalogs)
            diff = format_diff(plan)
            sys.stdout.write(diff or "no changes\n")
            if args.no_apply:
                return 0
            return write_plan(plan, reload=not args.no_reload)
        return interactive(catalogs, args.option, not args.no_apply, not args.no_reload)
    except UIEditorError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
