---
name: Linux Theming
description: Customize Linux desktop appearance — GTK/Qt themes, icons, fonts, colors, wallpapers, and XDG config files; use for Linux theming and desktop look requests.
---

# Linux Theming

## Workflow

1. **Identify the stack.** Determine desktop environment or compositor, session type (Wayland/X11), toolkit versions (GTK 3/4, Qt 5/6), and current settings before changing anything. For Omarchy desktops, defer to the `omarchy` skill for user-facing customization.
2. **Locate authoritative config.** Check `~/.config/`, `~/.local/share/`, and environment variables (`XDG_CONFIG_HOME`, `XDG_DATA_HOME`, `QT_QPA_PLATFORMTHEME`, `GTK_THEME`). Read existing files before editing; back up anything being replaced.
3. **Apply changes minimally.** Common levers:
   - GTK: `~/.config/gtk-3.0/settings.ini`, `~/.config/gtk-4.0/settings.ini`, `gsettings` keys under `org.gnome.desktop.interface` where applicable.
   - Qt: `qt5ct`/`qt6ct` config or environment variables for style, palette, and icons.
   - Fonts: fontconfig in `~/.config/fontconfig/`; verify installed families with `fc-list`.
   - Icons and cursors: `~/.icons`, `~/.local/share/icons`, `XDG_DATA_DIRS`.
   - Wallpapers: compositor-specific config or `feh`/`swaybg`/`hyprpaper` as appropriate.
4. **Validate.** Check installed theme/icon names actually exist, confirm config syntax, and ask the operator to verify the rendered result when a live desktop is involved. Report how to revert.

## Guardrails

- Do not install packages, themes, or fonts without explicit approval.
- Do not use `sudo` or edit system-wide files without explicit approval.
- Never delete or overwrite existing user config without a backup.
- Wayland and X11 settings differ; verify which session is active rather than assuming.
