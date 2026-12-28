return {
  "folke/lazydev.nvim",
  ft = "lua", -- only load on lua files
  opts = {
    library = {
      { path = "lazy.nvim", words = { "lazy%.nvim" } },
      -- Plugin specs often use plugin globals/annotations without `require`.
      -- Pre-load their libraries when those names appear in the buffer.
      { path = "snacks.nvim", words = { "Snacks", "snacks%." } },
      { path = "noice.nvim", words = { "Noice", "CmdlineFormat" } },
      { path = "flash.nvim", words = { "Flash%." } },
      { path = "blink.cmp", words = { "blink%.cmp%." } },
      { path = "trouble.nvim", words = { "trouble%." } },
      { path = "barbecue.nvim", words = { "barbecue%." } },
      { path = "indent-blankline.nvim", words = { "ibl%." } },
      { path = "rainbow-delimiters.nvim", words = { "rainbow_delimiters%." } },
      { path = "ollama.nvim", words = { "Ollama%." } },
    },
    -- Enable for our own config, and for projects without their own .luarc.json.
    -- ~/.config/nvim is a symlink to ~/.dotfiles/nvim, so compare real paths.
    enabled = function(root_dir)
      local config_root = vim.uv.fs_realpath(vim.fn.stdpath("config"))
      return (config_root ~= nil and vim.uv.fs_realpath(root_dir) == config_root)
        or not vim.uv.fs_stat(root_dir .. "/.luarc.json")
    end,
  },
}
