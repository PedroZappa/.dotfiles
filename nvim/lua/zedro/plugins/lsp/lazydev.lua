return {
  "folke/lazydev.nvim",
  ft = "lua", -- only load on lua files
  opts = {
    library = {
      { path = "lazy.nvim", words = { "lazy%.nvim" } },
    },
    -- Enable for our own config, and for projects without their own .luarc.json.
    enabled = function(root_dir)
      return root_dir == vim.fn.stdpath("config")
        or not vim.uv.fs_stat(root_dir .. "/.luarc.json")
    end,
  },
}
