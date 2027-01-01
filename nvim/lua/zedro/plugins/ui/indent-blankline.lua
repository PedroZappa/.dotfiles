return {
  "lukas-reineke/indent-blankline.nvim",
  main = "ibl",
  lazy = true,
  event = { "BufReadPre", "BufNewFile" },
  ---@module "ibl"
  ---@type ibl.config
  opts = {
  },
  config = function ()
    local highlight = {
      -- "LightPurple",
      "DarkPurple",
    }
    local hooks = require "ibl.hooks"
    -- create the highlight groups in the highlight setup hook, so they are reset
    -- every time the colorscheme changes
    hooks.register(hooks.type.HIGHLIGHT_SETUP, function ()
      -- vim.api.nvim_set_hl(0, "LightPurple", { fg = palette.base.purple })
      vim.api.nvim_set_hl(0, "DarkPurple", { fg = require("zedro.palette").accent.purple_soft })
    end)

    require("ibl").setup {
      indent = { highlight = highlight },
      exclude = { filetypes = { "markdown" } },
    }
  end,
}
