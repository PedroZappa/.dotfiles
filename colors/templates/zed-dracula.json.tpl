{
  "$schema": "https://zed.dev/schema/themes/v0.1.0.json",
  "name": "Dracula",
  "author": "Ben Hamment, Zedro (palette overrides)",
  "themes": [
    {
      "name": "Dracula",
      "appearance": "dark",
      "style": {
        "border": "{{accent.purple_soft.rgba:cc}}",
        "border.variant": "{{base.purple.rgba:33}}",
        "border.focused": "{{base.purple.rgba:77}}",
        "border.selected": "{{base.purple.rgba:bb}}",
        "border.transparent": "{{accent.surface.rgba:00}}",
        "border.disabled": null,
        "elevated_surface.background": "{{accent.surface.rgba:ee}}",
        "surface.background": "{{base.bg.rgba:ee}}",
        "background": "{{base.bg.rgba:33}}",
        "element.background": "{{accent.surface.rgba:ff}}",
        "element.hover": "{{accent.purple_soft.rgba:66}}",
        "element.active": "{{accent.purple.rgba:99}}",
        "element.selected": "{{accent.selection.rgba:ff}}",
        "element.disabled": "{{base.white.rgba:ff}}",
        "drop_target.background": "{{accent.purple_soft.rgba:66}}",
        "ghost_element.background": "{{accent.surface.rgba:00}}",
        "ghost_element.hover": "{{base.purple.rgba:35}}",
        "ghost_element.active": "{{base.purple.rgba:50}}",
        "ghost_element.selected": "{{base.purple.rgba:25}}",
        "ghost_element.disabled": "{{base.red.rgba:ff}}",
        "text": "{{base.fg.rgba:ff}}",
        "text.muted": "{{base.comment.rgba:ff}}",
        "text.placeholder": "{{base.purple.rgba:80}}",
        "text.disabled": "{{base.purple.rgba:50}}",
        "text.accent": "{{base.purple.rgba:ff}}",
        "icon": null,
        "icon.muted": null,
        "icon.disabled": null,
        "icon.placeholder": null,
        "icon.accent": null,
        "status_bar.background": "{{accent.surface.rgba:bb}}",
        "title_bar.background": "{{accent.surface.rgba:bb}}",
        "toolbar.background": "{{base.bg.rgba:ff}}",
        "tab_bar.background": "{{accent.surface.rgba:bb}}",
        "tab.inactive_background": "{{accent.surface.rgba:ff}}",
        "tab.active_background": "{{base.bg.rgba:ff}}",
        "search.match_background": "{{accent.green.rgba:50}}",
        "panel.background": "{{accent.surface.rgba:bb}}",
        "panel.focused_border": null,
        "pane.focused_border": null,
        "scrollbar_thumb.background": "{{base.purple.rgba:77}}",
        "scrollbar.thumb.hover_background": "{{base.purple.rgba:ff}}",
        "scrollbar.thumb.border": "{{accent.surface.rgba:00}}",
        "scrollbar.track.background": "{{accent.surface.rgba:ff}}",
        "scrollbar.track.border": "{{base.purple.rgba:44}}",
        "editor.foreground": "{{base.fg.rgba:ff}}",
        "editor.background": "{{base.bg.rgba:ff}}",
        "editor.gutter.background": "{{base.bg.rgba:ff}}",
        "editor.subheader.background": "{{accent.surface.rgba:ee}}",
        "editor.active_line.background": "{{base.purple.rgba:33}}",
        "editor.highlighted_line.background": "{{base.selection.rgba:ff}}",
        "editor.line_number": "{{base.bright_blue.rgba:80}}",
        "editor.active_line_number": "{{accent.yellow.rgba:ff}}",
        "editor.invisible": "{{base.fg.rgba:30}}",
        "editor.wrap_guide": "{{base.fg.rgba:28}}",
        "editor.active_wrap_guide": "{{base.purple.rgba:65}}",
        "editor.document_highlight.read_background": "{{base.purple.rgba:40}}",
        "editor.document_highlight.write_background": "{{base.selection.rgba:ff}}",
        "link_text.hover": "{{base.cyan.rgba:ff}}",
        "conflict": "{{base.orange.rgba:ff}}",
        "conflict.background": "{{base.orange.rgba:33}}",
        "conflict.border": "{{base.orange.rgba:ff}}",
        "created": "{{base.bright_green.rgba:ff}}",
        "created.background": "{{base.bright_green.rgba:33}}",
        "created.border": "{{base.bright_green.rgba:ff}}",
        "deleted": "{{base.red.rgba:ff}}",
        "deleted.background": "{{base.red.rgba:33}}",
        "deleted.border": "{{base.red.rgba:ff}}",
        "error": "{{base.bright_red.rgba:ff}}",
        "error.background": "{{accent.surface.rgba:ee}}",
        "error.border": "{{base.bright_red.rgba:ff}}",
        "hidden": "{{base.gutter_fg.rgba:ff}}",
        "hidden.background": "{{accent.surface.rgba:ee}}",
        "hidden.border": "{{base.gutter_fg.rgba:ff}}",
        "hint": "{{base.comment.rgba:ff}}",
        "hint.background": null,
        "hint.border": null,
        "ignored": "{{base.purple.rgba:50}}",
        "ignored.background": "{{accent.purple_soft.rgba:ff}}",
        "ignored.border": null,
        "info": "{{base.cyan.rgba:ff}}",
        "info.background": "{{accent.surface.rgba:ee}}",
        "info.border": "{{base.cyan.rgba:ff}}",
        "modified": "{{base.cyan.rgba:ff}}",
        "modified.background": null,
        "modified.border": null,
        "predictive": "{{base.white.rgba:ff}}",
        "predictive.background": null,
        "predictive.border": null,
        "renamed": null,
        "renamed.background": "{{accent.surface.rgba:ee}}",
        "renamed.border": null,
        "success": "{{base.green.rgba:ff}}",
        "success.background": "{{accent.surface.rgba:ee}}",
        "success.border": "{{base.green.rgba:ff}}",
        "unreachable": null,
        "unreachable.border": null,
        "warning": "{{base.yellow.rgba:ff}}",
        "warning.background": "{{accent.surface.rgba:ee}}",
        "warning.border": "{{base.yellow.rgba:ff}}",
        "players": [
          {
            "cursor": "{{base.purple.rgba:ff}}",
            "background": "{{base.purple.rgba:ff}}",
            "selection": "{{base.purple.rgba:33}}"
          },
          {
            "cursor": "{{base.green.rgba:ff}}",
            "background": "{{base.green.rgba:ff}}",
            "selection": "{{base.green.rgba:33}}"
          },
          {
            "cursor": "{{base.pink.rgba:ff}}",
            "background": "{{base.pink.rgba:ff}}",
            "selection": "{{base.pink.rgba:33}}"
          },
          {
            "cursor": "{{base.yellow.rgba:ff}}",
            "background": "{{base.yellow.rgba:ff}}",
            "selection": "{{base.yellow.rgba:33}}"
          },
          {
            "cursor": "{{base.cyan.rgba:ff}}",
            "background": "{{base.cyan.rgba:ff}}",
            "selection": "{{base.cyan.rgba:33}}"
          },
          {
            "cursor": "{{base.orange.rgba:ff}}",
            "background": "{{base.orange.rgba:ff}}",
            "selection": "{{base.orange.rgba:33}}"
          },
          {
            "cursor": "{{base.red.rgba:ff}}",
            "background": "{{base.red.rgba:ff}}",
            "selection": "{{base.red.rgba:33}}"
          }
        ],
        "syntax": {
          "attribute": {
            "color": "{{base.pink.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          },
          "boolean": {
            "color": "{{base.pink.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          },
          "comment": {
            "color": "{{base.comment.rgba:ff}}",
            "font_style": "italic",
            "font_weight": null
          },
          "comment.doc": {
            "color": "{{base.cyan.rgba:ff}}",
            "font_style": "italic",
            "font_weight": null
          },
          "constant": {
            "color": "{{base.purple.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          },
          "constructor": {
            "color": "{{base.pink.rgba:ff}}",
            "font_style": "bold",
            "font_weight": null
          },
          "embedded": {
            "color": "{{base.fg.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          },
          "emphasis": {
            "color": "{{base.yellow.rgba:ff}}",
            "font_style": "italic",
            "font_weight": null
          },
          "emphasis.strong": {
            "color": "{{base.orange.rgba:ff}}",
            "font_style": null,
            "font_weight": 700
          },
          "enum": {
            "color": "{{base.purple.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          },
          "function": {
            "color": "{{base.green.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          },
          "hint": {
            "color": "{{base.purple.rgba:ff}}",
            "font_style": null,
            "font_weight": 700
          },
          "keyword": {
            "color": "{{base.pink.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          },
          "label": {
            "color": "{{base.fg.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          },
          "link_text": {
            "color": "{{base.pink.rgba:ff}}",
            "font_style": "normal",
            "font_weight": null
          },
          "link_uri": {
            "color": "{{base.cyan.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          },
          "number": {
            "color": "{{base.purple.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          },
          "operator": {
            "color": "{{base.pink.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          },
          "predictive": {
            "color": null,
            "font_style": "italic",
            "font_weight": null
          },
          "preproc": {
            "color": "{{base.comment.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          },
          "primary": {
            "color": null,
            "font_style": null,
            "font_weight": null
          },
          "property": {
            "color": "{{base.cyan.rgba:ff}}",
            "font_style": "italic",
            "font_weight": null
          },
          "punctuation": {
            "color": "{{base.pink.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          },
          "punctuation.bracket": {
            "color": "{{base.fg.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          },
          "punctuation.delimiter": {
            "color": "{{base.pink.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          },
          "punctuation.list_marker": {
            "color": "{{base.cyan.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          },
          "punctuation.special": {
            "color": "{{base.pink.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          },
          "string": {
            "color": "{{base.yellow.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          },
          "string.escape": {
            "color": "{{base.pink.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          },
          "string.regex": {
            "color": "{{base.red.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          },
          "string.special": {
            "color": "{{base.pink.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          },
          "string.special.symbol": {
            "color": "{{base.purple.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          },
          "tag": {
            "color": "{{base.pink.rgba:ff}}",
            "font_style": "bold",
            "font_weight": null
          },
          "text.literal": {
            "color": "{{base.green.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          },
          "title": {
            "color": "{{base.purple.rgba:ff}}",
            "font_style": null,
            "font_weight": 600
          },
          "type": {
            "color": "{{base.cyan.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          },
          "type.interface": {
            "color": "{{base.cyan.rgba:ff}}",
            "font_style": "italic",
            "font_weight": null
          },
          "type.super": {
            "color": "{{base.cyan.rgba:ff}}",
            "font_style": "italic",
            "font_weight": null
          },
          "variable": {
            "color": "{{base.fg.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          },
          "variable.member": {
            "color": "{{base.fg.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          },
          "variable.parameter": {
            "color": "{{base.orange.rgba:ff}}",
            "font_style": "italic",
            "font_weight": null
          },
          "variable.special": {
            "color": "{{base.purple.rgba:ff}}",
            "font_style": "italic",
            "font_weight": null
          },
          "variant": {
            "color": "{{base.purple.rgba:ff}}",
            "font_style": null,
            "font_weight": null
          }
        },
        "terminal.background": "{{accent.surface.rgba:ff}}",
        "terminal.foreground": "{{base.fg.rgba:ff}}",
        "terminal.bright_foreground": "{{base.bright_white.rgba:ff}}",
        "terminal.dim_foreground": "{{base.white.rgba:ff}}",
        "terminal.ansi.black": "{{ansi.black.rgba:ff}}",
        "terminal.ansi.bright_black": "{{ansi.bright_black.rgba:ff}}",
        "terminal.ansi.dim_black": "{{base.menu.rgba:ff}}",
        "terminal.ansi.red": "{{ansi.red.rgba:ff}}",
        "terminal.ansi.bright_red": "{{ansi.bright_red.rgba:ff}}",
        "terminal.ansi.dim_red": "{{ansi.red.rgba:cc}}",
        "terminal.ansi.green": "{{ansi.green.rgba:ff}}",
        "terminal.ansi.bright_green": "{{ansi.bright_green.rgba:ff}}",
        "terminal.ansi.dim_green": "{{ansi.green.rgba:cc}}",
        "terminal.ansi.yellow": "{{ansi.yellow.rgba:ff}}",
        "terminal.ansi.bright_yellow": "{{ansi.bright_yellow.rgba:ff}}",
        "terminal.ansi.dim_yellow": "{{ansi.yellow.rgba:cc}}",
        "terminal.ansi.blue": "{{ansi.blue.rgba:ff}}",
        "terminal.ansi.bright_blue": "{{ansi.bright_blue.rgba:ff}}",
        "terminal.ansi.dim_blue": "{{ansi.blue.rgba:cc}}",
        "terminal.ansi.magenta": "{{ansi.magenta.rgba:ff}}",
        "terminal.ansi.bright_magenta": "{{ansi.bright_magenta.rgba:ff}}",
        "terminal.ansi.dim_magenta": "{{ansi.magenta.rgba:cc}}",
        "terminal.ansi.cyan": "{{ansi.cyan.rgba:ff}}",
        "terminal.ansi.bright_cyan": "{{ansi.bright_cyan.rgba:ff}}",
        "terminal.ansi.dim_cyan": "{{ansi.cyan.rgba:cc}}",
        "terminal.ansi.white": "{{ansi.white.rgba:ff}}",
        "terminal.ansi.bright_white": "{{ansi.bright_white.rgba:ff}}",
        "terminal.ansi.dim_white": "{{ansi.white.rgba:cc}}"
      }
    }
  ]
}
