#!/usr/bin/env python3
"""Build the OpenCode V2 theme from colors/zedro-dracula.toml.

The default theme mirrors what OpenCode's `system` theme derives from the
terminal: foreground/background plus ANSI 1-6 and 9-10, with luma-derived
surface and diff fills. colors/opencode-theme-overrides.toml then layers
explicit per-token overrides on top, before OpenCode reads the theme.

Override values must be either a palette token reference ("base.fg") or a hex
literally present in colors/zedro-dracula.toml. Override keys are dotted paths
into the V2 theme tree (e.g. "text.base", "syntax.keyword", "@dialog.background.base").
"""

import json
import re
import tomllib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PALETTE_FILE = ROOT / "colors" / "zedro-dracula.toml"
OVERRIDES_FILE = ROOT / "colors" / "opencode-theme-overrides.toml"

STEPS = ("100", "200", "300", "400", "500", "600", "700", "800", "900")
HUES = ("gray", "red", "orange", "yellow", "green", "cyan", "blue", "purple")
ALIASES = {"accent": "$hue.green", "interactive": "$hue.green", "neutral": "$hue.gray"}

# Light anchor -> dark anchor pairs for the 9-step dark-mode hue ramps.
# Each step is a linear RGB mix derived from global palette tokens.
HUE_ANCHORS = {
    "gray": ("base.fg", "base.white"),
    "red": ("base.bright_red", "base.red"),
    "orange": ("base.orange", "base.orange"),
    "yellow": ("base.bright_yellow", "base.yellow"),
    "green": ("base.bright_green", "accent.green"),
    "cyan": ("base.bright_cyan", "base.cyan"),
    "blue": ("base.bright_blue", "base.purple"),
    "purple": ("base.bright_blue", "accent.purple"),
}


def rgb(hex_color):
    """Return (r, g, b) floats in 0..255 for a #RRGGBB color."""
    value = hex_color.lstrip("#")
    if len(value) != 6:
        raise ValueError(f"expected #RRGGBB, got {hex_color!r}")
    return tuple(int(value[i:i + 2], 16) for i in (0, 2, 4))


def hex_of(channels):
    """Format 0..255 RGB values as uppercase #RRGGBB."""
    return "#" + "".join(f"{max(0, min(255, round(c))):02X}" for c in channels)


def mix(a, b, ratio):
    """Linear RGB interpolation from a to b by ratio."""
    ca, cb = rgb(a), rgb(b)
    return hex_of(ca[i] + (cb[i] - ca[i]) * ratio for i in range(3))


def luma(hex_color):
    """Perceptual luma used by OpenCode's system theme derivation."""
    r, g, b = rgb(hex_color)
    return 0.299 * r + 0.587 * g + 0.114 * b


def derive_system(flat):
    """Reproduce OpenCode's dark `system` derivation from terminal OSC colors."""
    bg = flat["accent.surface"]
    fg = flat["base.fg"]
    ansi = {
        1: flat["ansi.red"],
        2: flat["ansi.green"],
        3: flat["ansi.yellow"],
        4: flat["ansi.blue"],
        5: flat["ansi.magenta"],
        6: flat["ansi.cyan"],
        9: flat["ansi.bright_red"],
        10: flat["ansi.bright_green"],
    }

    # OpenCode's wa(): 12 raised shades from the terminal background.
    background = luma(bg)
    r, g, b = rgb(bg)
    shades = {}
    for k in range(1, 13):
        f = k / 12
        if background < 10:
            v = int(f * 0.4 * 255)
            shades[k] = hex_of((v, v, v))
        else:
            factor = (background + (255 - background) * f * 0.4) / background
            shades[k] = hex_of((r * factor, g * factor, b * factor))

    # OpenCode's xa(): muted foreground text.
    if background < 10:
        muted_value = 180
    else:
        muted_value = min(int(160 + background * 0.3), 200)
    muted = hex_of((muted_value, muted_value, muted_value))

    blend = lambda color, ratio: mix(bg, color, ratio)
    return {
        "bg": bg,
        "fg": fg,
        "muted": muted,
        "faint": mix(muted, bg, 0.45),
        "raised_base": shades[2],
        "raised_high": shades[3],
        "raised_max": shades[6],
        "border": shades[7],
        "scrollbar": shades[8],
        "primary": ansi[6],
        "primary_hovered": flat["ansi.bright_cyan"],
        "secondary": ansi[5],
        "secondary_hovered": flat["ansi.bright_magenta"],
        "error": ansi[1],
        "warning": ansi[3],
        "success": ansi[2],
        "info": ansi[6],
        "error_hovered": ansi[9],
        "warning_hovered": flat["ansi.bright_yellow"],
        "success_hovered": ansi[10],
        "info_hovered": flat["ansi.bright_cyan"],
        "diff_added": ansi[2],
        "diff_removed": ansi[1],
        "diff_context": shades[7],
        "diff_highlight_added": ansi[10],
        "diff_highlight_removed": ansi[9],
        "diff_added_bg": blend(ansi[2], 0.22),
        "diff_removed_bg": blend(ansi[1], 0.22),
        "diff_context_bg": shades[2],
        "diff_added_lineno_bg": mix(shades[2], ansi[2], 0.22),
        "diff_removed_lineno_bg": mix(shades[2], ansi[1], 0.22),
        "find_match_bg": blend(ansi[3], 0.35),
        "find_current_bg": blend(ansi[2], 0.45),
        "feedback_error_bg": blend(ansi[1], 0.14),
        "feedback_warning_bg": blend(ansi[3], 0.14),
        "feedback_success_bg": blend(ansi[2], 0.14),
        "feedback_info_bg": blend(ansi[6], 0.14),
        "syntax_comment": muted,
        "syntax_keyword": ansi[5],
        "syntax_function": ansi[4],
        "syntax_variable": fg,
        "syntax_string": ansi[2],
        "syntax_number": ansi[3],
        "syntax_type": ansi[6],
        "syntax_operator": ansi[6],
        "syntax_punctuation": fg,
        "markdown_link": ansi[4],
        "markdown_link_text": ansi[6],
        "markdown_code": ansi[2],
        "markdown_block_quote": ansi[3],
        "markdown_emphasis": ansi[3],
        "markdown_horizontal_rule": shades[7],
        "markdown_list_item": ansi[4],
        "markdown_list_enumeration": ansi[6],
        "markdown_image": ansi[4],
        "markdown_image_text": ansi[6],
    }


def hue_scales(flat):
    """Build 9-step dark-mode hue scales from global palette anchors."""
    surface = flat["accent.surface"]
    scales = {}
    for name in HUES:
        light_anchor, mid_anchor = HUE_ANCHORS[name]
        light = flat[light_anchor]
        mid = flat[mid_anchor]
        if name == "orange":
            light = mix(mid, flat["base.fg"], 0.35)
        dark = mix(mid, surface, 0.88)
        scales[name] = {
            "100": light,
            "200": mix(light, mid, 1 / 3),
            "300": mix(light, mid, 2 / 3),
            "400": mid,
            "500": mix(mid, dark, 1 / 5),
            "600": mix(mid, dark, 2 / 5),
            "700": mix(mid, dark, 3 / 5),
            "800": mix(mid, dark, 4 / 5),
            "900": dark,
        }
    scales.update(ALIASES)
    return scales


def build_base(d):
    """Build the complete V2 `base` semantic token tree from derived colors."""
    disabled_text = d["faint"]
    disabled_bg = d["raised_high"]

    def states(base, hovered, focused=None, disabled=disabled_bg):
        focused = focused or hovered
        return {
            "base": base,
            "$hovered": hovered,
            "$focused": focused,
            "$pressed": hovered,
            "$selected": focused,
            "$disabled": disabled,
        }

    primary = states(d["primary"], d["primary_hovered"], disabled=disabled_bg)
    secondary = states(d["secondary"], d["secondary_hovered"], disabled=disabled_bg)
    destructive = states(d["error"], d["error_hovered"], disabled=disabled_bg)
    text_action = {
        "primary": {**primary, "$disabled": disabled_text},
        "secondary": {**secondary, "$disabled": disabled_text},
        "destructive": {**destructive, "$disabled": disabled_text},
    }
    bg_action = {
        "primary": {**primary, "base": d["raised_max"], "$hovered": d["border"]},
        "secondary": bg_action_secondary(d),
        "destructive": {**destructive, "base": d["feedback_error_bg"]},
    }
    formfield_text = {
        "base": d["fg"], "$hovered": d["fg"], "$focused": d["fg"],
        "$pressed": d["fg"], "$selected": d["primary"], "$disabled": disabled_text,
    }
    formfield_bg = {
        "base": d["raised_base"], "$hovered": d["raised_high"],
        "$focused": d["raised_max"], "$pressed": d["raised_max"],
        "$selected": d["border"], "$disabled": d["raised_base"],
    }

    base = {
        "categorical": ["accent", "purple", "green", "blue"],
        "text": {
            "base": d["fg"],
            "muted": d["muted"],
            "faint": d["faint"],
            "selection": d["fg"],
            "action": text_action,
            "formfield": formfield_text,
            "feedback": {
                name: {
                    "base": d[name],
                    "muted": mix(d[name], d["muted"], 0.35),
                }
                for name in ("error", "warning", "success", "info")
            },
        },
        "background": {
            "base": d["bg"],
            "selection": d["raised_max"],
            "raised": {
                "base": d["raised_base"],
                "high": d["raised_high"],
                "max": d["raised_max"],
            },
            "action": bg_action,
            "formfield": formfield_bg,
            "feedback": {
                "error": {"base": d["feedback_error_bg"]},
                "warning": {"base": d["feedback_warning_bg"]},
                "success": {"base": d["feedback_success_bg"]},
                "info": {"base": d["feedback_info_bg"]},
            },
        },
        "border": {"base": d["border"]},
        "scrollbar": {"base": d["scrollbar"]},
        "diff": {
            "text": {
                "added": d["diff_added"],
                "removed": d["diff_removed"],
                "context": d["muted"],
                "hunkHeader": d["diff_context"],
            },
            "background": {
                "added": d["diff_added_bg"],
                "removed": d["diff_removed_bg"],
                "context": d["diff_context_bg"],
            },
            "highlight": {
                "added": d["diff_highlight_added"],
                "removed": d["diff_highlight_removed"],
            },
            "lineNumber": {
                "text": d["muted"],
                "background": {
                    "added": d["diff_added_lineno_bg"],
                    "removed": d["diff_removed_lineno_bg"],
                },
            },
        },
        "find": {
            "text": {"current": d["bg"]},
            "background": {"match": d["find_match_bg"], "current": d["find_current_bg"]},
        },
        "syntax": {
            "comment": d["syntax_comment"],
            "keyword": d["syntax_keyword"],
            "function": d["syntax_function"],
            "variable": d["syntax_variable"],
            "string": d["syntax_string"],
            "number": d["syntax_number"],
            "type": d["syntax_type"],
            "operator": d["syntax_operator"],
            "punctuation": d["syntax_punctuation"],
        },
        "markdown": {
            "text": d["fg"],
            "heading": d["fg"],
            "link": d["markdown_link"],
            "linkText": d["markdown_link_text"],
            "code": d["markdown_code"],
            "blockQuote": d["markdown_block_quote"],
            "emphasis": d["markdown_emphasis"],
            "strong": d["fg"],
            "horizontalRule": d["markdown_horizontal_rule"],
            "listItem": d["markdown_list_item"],
            "listEnumeration": d["markdown_list_enumeration"],
            "image": d["markdown_image"],
            "imageText": d["markdown_image_text"],
            "codeBlock": d["fg"],
        },
        "@dialog": {
            "background": {
                "base": d["raised_base"],
                "raised": {"high": d["raised_high"], "max": d["raised_max"]},
                "action": {
                    "primary": {"$hovered": d["border"]},
                    "secondary": {"$hovered": d["border"]},
                },
            },
        },
    }
    return base


def bg_action_secondary(d):
    return {
        "base": d["raised_high"],
        "$hovered": d["raised_max"],
        "$focused": d["border"],
        "$pressed": d["border"],
        "$selected": d["border"],
        "$disabled": d["raised_base"],
    }


def parse_overrides(path):
    """Load override entries; keys are dotted paths, values are palette refs."""
    if not path.exists():
        return {}
    data = tomllib.loads(path.read_text(encoding="utf-8"))
    overrides = {}
    for key, value in data.items():
        if not isinstance(key, str) or not isinstance(value, str):
            raise SystemExit(f"override error: expected string value for {key!r} in {path}")
        overrides[key] = value
    return overrides


def apply_overrides(theme, overrides, flat, allowed_hex):
    """Apply validated overrides to the theme tree; fail closed on bad input."""
    for path, value in overrides.items():
        if value in flat:
            color = flat[value]
        elif re.fullmatch(r"#[0-9A-Fa-f]{6}", value) and value.upper() in allowed_hex:
            color = value.upper()
        else:
            raise SystemExit(
                f"override error: {path!r} = {value!r} is not a palette token or palette hex"
            )
        parts = path.split(".")
        if parts[0] not in ("base", "dark"):
            parts = ["base", *parts]
        node = theme
        for part in parts[:-1]:
            if part not in node or not isinstance(node[part], dict):
                raise SystemExit(f"override error: unknown path {path!r}")
            node = node[part]
        if parts[-1] not in node or not isinstance(node[parts[-1]], str):
            raise SystemExit(f"override error: unknown color token {path!r}")
        node[parts[-1]] = color
    return theme


def build(flat, overrides=None):
    """Return the complete V2 theme dict for the global palette + overrides."""
    allowed_hex = {v for k, v in flat.items() if re.fullmatch(r"#[0-9A-F]{6}", v)}
    d = derive_system(flat)
    theme = {
        "$schema": "https://opencode.ai/theme.json",
        "base": build_base(d),
        "dark": {"hue": hue_scales(flat)},
    }
    return apply_overrides(theme, overrides or {}, flat, allowed_hex)


def render(flat, _raw=None):
    """Render the theme JSON for scripts/colors/generate.py."""
    overrides = parse_overrides(OVERRIDES_FILE)
    return json.dumps(build(flat, overrides), indent=2) + "\n"
