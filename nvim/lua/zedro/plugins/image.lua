return {
  '3rd/image.nvim',
  -- Local patched fork kept in dotfiles; tests/upstream proposals happen later.
  dir = vim.fn.stdpath('config') .. '/patched/image.nvim',
  lazy = false,
  config = function()
    require('image').setup({
      backend = 'kitty',
      -- tmux passthrough is enabled and ImageMagick is installed, so try native
      -- kitty placement; it avoids writing placeholder cells into the terminal.
      kitty_method = 'normal',
      processor = 'magick_cli',
      editor_only_render_when_focused = true,
    })
  end,
}
