-- Rex terminal config, linked from ~/.dotfiles by scripts/setup.sh.
-- Palette: rex/zedro-dracula.conf, generated from colors/zedro-dracula.toml
-- by `make colors` (scripts/colors/generate.py).

local config_home = os.getenv("XDG_CONFIG_HOME")
  or (os.getenv("HOME") .. "/.config")
local theme_path = config_home .. "/rex/zedro-dracula.conf"

-- Re-import the generated palette and select it after `make colors`.
-- Run from the Rex command palette, or: rex -C <client> do zedro_dracula_theme
rex.action({
  name = "zedro_dracula_theme",
  title = "Apply Zedro Dracula Theme",
  description = "Import ~/.config/rex/zedro-dracula.conf into Rex and select it",
  category = "Theme",
  run = function(ctx, args)
    rex.client.queue("client.theme.import", { path = theme_path })
  end,
})
