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
EXPECTED_SLOTS = {
    "yazi": 2, "nvim": 2,
    "tmux-windows": 4, "tmux-panes": 3,
    "tmux-window-sep-glyph": 1, "tmux-window-sep-color": 1,
    "tmux-icon-session": 1, "tmux-icon-active-window": 1, "tmux-icon-date": 1,
    "tmux-icon-clock": 1, "tmux-icon-divider": 2,
    "tmux-alerts": 4, "tmux-tab-ellipsis": 1,
    "tmux-status-position": 1, "tmux-status-justify": 1,
    "tmux-pane-border-status": 1, "tmux-pane-border-lines": 1,
    "tmux-status-lengths": 2,
}


class UIEditorError(Exception):
    """Catalog or target state error."""


BACK = object()
"""Returned by a picker when the user presses Ctrl-B to go to the prior menu."""

EXPECT_BACK = "ctrl-b"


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


def current_pair(option_name: str, catalogs: dict) -> dict:
    values, choice = detect_option(OPTION_BY_NAME[option_name], catalogs)
    if choice:
        return choice
    # custom pair: build a display dict from raw values
    return {"id": "custom", "title": "custom", "open": values["open"], "close": values["close"]}


def as_glyph(value: str) -> str:
    """Accept either a hex codepoint (catalog) or a literal glyph."""
    if len(value) <= 6 and all(ch in "0123456789abcdefABCDEF" for ch in value):
        return chr(int(value, 16))
    return value


def pair_glyphs(choice: dict) -> tuple[str, str]:
    return as_glyph(choice["open"]), as_glyph(choice["close"])


def render_option_preview(option: Target, choice: dict, colors: dict[str, str], catalogs: dict) -> str:
    """Render a focused ANSI preview of the option with the candidate choice applied."""
    reset, p = "\x1b[0m", colors
    surface, bg, fg, black = p["surface"], p["bg"], p["fg"], p["black"]
    purple, yellow, green, red, sel = p["purple"], p["yellow"], p["green"], p["red"], p["selection"]
    win = pair_glyphs(current_pair("tmux-windows", catalogs))
    pane = pair_glyphs(current_pair("tmux-panes", catalogs))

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
        glyph = current_pair("tmux-window-sep-glyph", catalogs)["char"] if option.name == "tmux-window-sep-color" else choice["char"]
        color_tok = current_pair("tmux-window-sep-color", catalogs)["value"] if option.name == "tmux-window-sep-glyph" else choice["value"]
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
        d = choice["char"] if option.name == "tmux-icon-date" else current_pair("tmux-icon-date", catalogs)["char"]
        k = choice["char"] if option.name == "tmux-icon-clock" else current_pair("tmux-icon-clock", catalogs)["char"]
        s = choice["char"] if option.name == "tmux-icon-divider" else current_pair("tmux-icon-divider", catalogs)["char"]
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
        f"  {ansi(fg=p['comment'], bg=surface)}Enter selects · Ctrl-B back · Esc cancels · tmux.conf auto-sources on apply{reset}",
    ])
    return "\n".join(lines) + "\n"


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


def fzf_env() -> dict[str, str]:
    env = os.environ.copy()
    env.setdefault("FZF_DEFAULT_OPTS_FILE", str(ROOT / "fzf" / "fzf.conf"))
    return env


def require_fzf() -> str:
    fzf = shutil.which("fzf")
    if not fzf:
        raise UIEditorError("fzf is required for interactive preview")
    return fzf


def run_fzf(args: list[str], text: str) -> tuple[int, str]:
    proc = subprocess.run(
        [require_fzf(), *args], input=text, text=True, encoding="utf-8",
        stdout=subprocess.PIPE, env=fzf_env(),
    )
    return proc.returncode, proc.stdout


def parse_expect(out: str) -> tuple[str, list[str]]:
    """Split fzf --expect output into (expected key, selected lines).

    Real fzf prints the expect key (or an empty line on Enter) before the
    selected lines. Fzf stubs without the sentinel line still parse as Enter,
    keeping non-interactive callers and tests compatible.
    """
    lines = out.splitlines()
    if lines and lines[0] == EXPECT_BACK:
        return EXPECT_BACK, lines[1:]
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
            "--bind=ctrl-a:select-all,ctrl-x:deselect-all",
        ],
        make_program_input(catalogs, colors, staged),
    )
    if rc == 130:
        return None
    if rc != 0:
        raise UIEditorError(f"fzf exited with {rc}")
    return [line.split("\t")[0] for line in out.splitlines() if line.strip()]


def pick_options(program: str, catalogs: dict, staged: dict | None = None) -> list[str] | object | None:
    options = [o for o in OPTIONS if o.program == program]
    if len(options) == 1:
        return [options[0].name]
    colors = load_config_colors()
    rc, out = run_fzf(
        [
            "--multi", "--ansi", "--reverse", "--height=~70%",
            "--delimiter=\t", "--with-nth=2,3", "--prompt=options> ",
            f"--header=Step 2 ({program}): choose options to configure · Tab toggles · Ctrl-A all · Ctrl-B back · Enter continues · Esc cancels",
            "--preview=" + preview_cmd("--preview-option", "{1}"),
            "--preview-window=right:55%:wrap",
            "--bind=ctrl-a:select-all,ctrl-x:deselect-all",
            f"--expect={EXPECT_BACK}",
        ],
        make_option_input(program, catalogs, colors, staged),
    )
    if rc == 130:
        return None
    if rc != 0:
        raise UIEditorError(f"fzf exited with {rc}")
    key, lines = parse_expect(out)
    if key == EXPECT_BACK:
        return BACK
    return [line.split("\t")[0] for line in lines if line.strip()]


def pick_choice(
    option: Target, catalogs: dict, step: int, total: int, staged_id: str | None = None,
) -> dict | object | None:
    choices = catalog_choices(option, catalogs)
    colors = load_config_colors()
    current = detect_option(option, catalogs)[1]
    rc, out = run_fzf(
        [
            "--ansi", "--reverse", "--cycle", "--height=~90%",
            "--delimiter=\t", "--with-nth=2,3", "--prompt=value> ",
            f"--header=Step 3 ({step}/{total}): {option.label} · ↑/↓ with live preview · Enter selects · Ctrl-B back · Esc cancels",
            "--preview=" + preview_cmd("--preview-choice", option.name, "{1}"),
            "--preview-window=right:62%:wrap",
            "--bind=ctrl-d:preview-page-down,ctrl-u:preview-page-up,?:toggle-preview",
            f"--expect={EXPECT_BACK}",
        ],
        make_choice_input(option, choices, staged_id or (current["id"] if current else None), colors),
    )
    if rc == 130:
        return None
    if rc != 0:
        raise UIEditorError(f"fzf exited with {rc}")
    key, lines = parse_expect(out)
    if key == EXPECT_BACK:
        return BACK
    cid = lines[0].split("\t")[0] if lines and lines[0].strip() else ""
    return find_choice(option, cid, catalogs) if cid else None


def preview_program(program: str, catalogs: dict, colors: dict) -> str:
    reset = "\x1b[0m"
    title, desc = PROGRAMS[program]
    current = detect_all(catalogs, program)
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


def interactive(catalogs: dict, preselected_options: list[str] | None, apply: bool, reload: bool) -> int:
    staged: dict[str, dict] = {}
    if preselected_options:
        queue = list(dict.fromkeys(preselected_options))
        for idx, name in enumerate(queue, start=1):
            choice = pick_choice(OPTION_BY_NAME[name], catalogs, idx, len(queue))
            if choice is None or choice is BACK:
                return 0
            staged[name] = choice
    else:
        programs: list[str] = []
        selected_options: dict[str, list[str]] = {}
        p_idx = 0
        while True:
            if not programs:
                picked = pick_programs(catalogs, staged)
                if picked is None:
                    return 0
                programs = picked
                if not programs:
                    continue
                selected_options = {}
                p_idx = 0
            if p_idx >= len(programs):
                queue = [name for program in programs for name in selected_options.get(program, [])]
                if not queue:
                    programs = []
                    continue
                total = len(queue)
                back_to_program: str | None = None
                while queue:
                    name = queue[0]
                    choice = pick_choice(
                        OPTION_BY_NAME[name], catalogs, total - len(queue) + 1, total,
                        staged.get(name, {}).get("id"),
                    )
                    if choice is BACK:
                        back_to_program = OPTION_BY_NAME[name].program
                        break
                    if choice is None:
                        return 0
                    staged[name] = choice
                    queue.pop(0)
                if back_to_program is not None:
                    if sum(1 for o in OPTIONS if o.program == back_to_program) == 1:
                        programs = []  # single-option tool has no option menu to go back to
                    else:
                        p_idx = programs.index(back_to_program)
                    continue
                break
            program = programs[p_idx]
            chosen = pick_options(program, catalogs, staged)
            if chosen is BACK:
                programs = []  # step back to the program/tool menu
                continue
            if chosen is None:
                return 0
            selected_options[program] = chosen
            p_idx += 1
        active = {name for program in programs for name in selected_options.get(program, [])}
        staged = {name: choice for name, choice in staged.items() if name in active}
    selections = [(OPTION_BY_NAME[name], choice) for name, choice in staged.items()]
    plan = plan_selections(selections, catalogs)
    diff = format_diff(plan)
    if not apply:
        sys.stdout.write(diff if diff else "no changes\n")
        return 0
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
    for relpath in changed:
        (ROOT / relpath).write_bytes(plan[relpath][1].encode("utf-8"))
        print(f"updated {relpath}")
    if reload and ".tmux.conf" in changed:
        ok, message = reload_tmux()
        print(message if ok else f"tmux reload skipped: {message}", file=sys.stdout if ok else sys.stderr)
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    action = parser.add_mutually_exclusive_group()
    action.add_argument("--list", action="store_true", help="list all options with current values and available choices")
    action.add_argument("--current", action="store_true", help="show current value of every option")
    action.add_argument("--check", action="store_true", help="validate catalogs and all option slots")
    action.add_argument("--preview-program", metavar="PROGRAM", help="print current settings for a program")
    action.add_argument("--preview-option", metavar="OPTION", help="print current rendered preview for an option")
    action.add_argument("--preview-choice", nargs=2, metavar=("OPTION", "CHOICE"), help="print focused preview for a choice")
    action.add_argument("--diff", nargs=2, metavar=("OPTION", "CHOICE"), help="print coloured diff for one choice without writing")
    action.add_argument("--set", nargs=2, metavar=("OPTION", "CHOICE"), help="apply one choice to one option")
    parser.add_argument("--no-apply", action="store_true", help="browse interactively without writing")
    parser.add_argument("--no-reload", action="store_true", help="do not run tmux source-file after applying")
    parser.add_argument("--option", action="append", choices=[o.name for o in OPTIONS], help="preselect option(s) in interactive mode")
    args = parser.parse_args()

    try:
        catalogs = load_catalogs()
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
            sys.stdout.write(preview_program(args.preview_program, catalogs, colors))
            return 0
        if args.preview_option:
            option = OPTION_BY_NAME.get(args.preview_option)
            if not option:
                raise UIEditorError(f"unknown option: {args.preview_option!r}")
            choice = current[option.name] or {
                "id": "custom", "title": "custom",
                **{k: v for k, v in detect_option(option, catalogs)[0].items()},
            }
            sys.stdout.write(render_option_preview(option, choice, colors, catalogs))
            return 0
        if args.preview_choice:
            name, cid = args.preview_choice
            option = OPTION_BY_NAME.get(name)
            if not option:
                raise UIEditorError(f"unknown option: {name!r}")
            sys.stdout.write(render_option_preview(option, find_choice(option, cid, catalogs), colors, catalogs))
            return 0
        if args.diff:
            name, cid = args.diff
            option = OPTION_BY_NAME.get(name)
            if not option:
                raise UIEditorError(f"unknown option: {name!r}")
            plan = plan_selections([(option, find_choice(option, cid, catalogs))], catalogs)
            sys.stdout.write(format_diff(plan, colored=True, colors=colors) or "no changes\n")
            return 0
        if args.set:
            name, cid = args.set
            option = OPTION_BY_NAME.get(name)
            if not option:
                raise UIEditorError(f"unknown option: {name!r}")
            plan = plan_selections([(option, find_choice(option, cid, catalogs))], catalogs)
            sys.stdout.write(format_diff(plan))
            return write_plan(plan, reload=not args.no_reload)
        return interactive(catalogs, args.option, not args.no_apply, not args.no_reload)
    except UIEditorError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
