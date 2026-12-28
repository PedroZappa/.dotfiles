return {
  "folke/which-key.nvim",
  lazy = true,
  keys = {
    { "<leader>", mode = { "n", "v" } },
  },
  init = function()
    vim.o.timeout = true
    vim.o.timeoutlen = 300
  end,
  -- which-key v3 options (v2 fields like prefix/silent/noremap are gone).
  opts = {
    delay = function(ctx)
      return ctx.plugin and 0 or 200
    end,
    plugins = {
      spelling = { enabled = true },
    },
  },
}
