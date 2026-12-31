#!/usr/bin/env python3
"""Render generated color configs from colors/zedro-dracula.toml.

The TOML palette is the single source of truth. Every target below is rendered
from a template in colors/templates/ using {{group.key}}, {{group.key.hex}},
{{group.key.rgb}} (R,G,B) and {{group.key.rgba:AA}} (#RRGGBBAA) tokens.

Usage:
  ./scripts/colors/generate.py            # write any changed targets
  ./scripts/colors/generate.py --check    # fail if any target has drifted
  ./scripts/colors/generate.py --list     # print generated target paths
"""

import argparse
import re
import sys
import tomllib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
PALETTE_FILE = ROOT / "colors" / "zedro-dracula.toml"
TEMPLATE_DIR = ROOT / "colors" / "templates"

# Generated file -> template in colors/templates/
TARGETS = {
    "scripts/colors.sh": "colors.sh.tpl",
    "scripts/opencode/wizard-colors.mjs": "wizard-colors.mjs.tpl",
    "nvim/lua/zedro/palette.lua": "palette.lua.tpl",
    "kitty/dracula.conf": "kitty-dracula.conf.tpl",
    "kitty/diff.conf": "kitty-diff.conf.tpl",
    "hypr/colors/dracula.conf": "hypr-dracula.conf.tpl",
    "eww/eww.scss": "eww.scss.tpl",
    "waybar/style.css": "waybar.css.tpl",
    "gtk/gtk-3.0/gtk.css": "gtk3.css.tpl",
    "gtk/gtk-4.0/gtk.css": "gtk4.css.tpl",
    "fuzzel.ini": "fuzzel.ini.tpl",
    "fuzzel/fuzzel.ini": "fuzzel-opaque.ini.tpl",
    "btop/themes/zedro-dracula.theme": "btop-zedro-dracula.theme.tpl",
    "zed/themes/dracula.json": "zed-dracula.json.tpl",
}

PLACEHOLDER = re.compile(r"\{\{([a-z0-9_.]+(?::[0-9a-fA-F]{2})?)\}\}")
HEX_COLOR = re.compile(r"#[0-9A-Fa-f]{6}\Z")
ALPHA = re.compile(r"[0-9A-Fa-f]{2}\Z")


def load_palette(path):
    """Flatten the TOML palette into {{token}} -> value mappings."""
    data = tomllib.loads(path.read_text(encoding="utf-8"))
    flat = {}
    for group, values in data.items():
        if not isinstance(values, dict):
            raise ValueError(f"expected table for [{group}] in {path}")
        for name, value in values.items():
            if not isinstance(value, str) or not HEX_COLOR.fullmatch(value):
                raise ValueError(f"invalid hex color {group}.{name}={value!r} in {path}")
            color = value.upper()
            key = f"{group}.{name}"
            flat[key] = color
            flat[f"{key}.hex"] = color.lstrip("#")
            flat[f"{key}.rgba"] = color
            channels = [str(int(color[i:i + 2], 16)) for i in (1, 3, 5)]
            flat[f"{key}.rgb"] = ",".join(channels)   # CSS rgba()
            flat[f"{key}.sgr"] = ";".join(channels)   # ANSI truecolor SGR
    return flat


def resolve(expr, flat):
    """Resolve a placeholder expression such as base.green.rgba:ee."""
    token, sep, alpha = expr.partition(":")
    if token not in flat:
        raise KeyError(f"unknown palette token {token!r}")
    if sep:
        if not ALPHA.fullmatch(alpha):
            raise ValueError(f"invalid alpha in {expr!r}")
        return "#" + flat[token].lstrip("#") + alpha
    return flat[token]


def render(template, flat):
    """Substitute every {{token}} in template text."""
    def substitute(match):
        try:
            return resolve(match.group(1), flat)
        except (KeyError, ValueError) as exc:
            raise SystemExit(f"template error: {exc}") from exc
    return PLACEHOLDER.sub(substitute, template)


def targets():
    """Yield (destination path, rendered content) pairs."""
    flat = load_palette(PALETTE_FILE)
    for relpath, template_name in TARGETS.items():
        template = (TEMPLATE_DIR / template_name).read_text(encoding="utf-8")
        yield ROOT / relpath, render(template, flat)


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="fail on drift")
    parser.add_argument("--list", action="store_true", help="list target paths")
    args = parser.parse_args(argv)

    if args.list:
        for relpath in TARGETS:
            print(relpath)
        return 0

    drift = []
    for dest, content in targets():
        rel = dest.relative_to(ROOT)
        current = dest.read_text(encoding="utf-8") if dest.exists() else None
        if current == content:
            if not args.check:
                print(f"unchanged {rel}")
            continue
        if args.check:
            drift.append(str(rel))
        else:
            dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_text(content, encoding="utf-8")
            print(f"rendered  {rel}")

    if drift:
        print("drift: " + ", ".join(drift), file=sys.stderr)
        print("run `make colors` to regenerate", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
