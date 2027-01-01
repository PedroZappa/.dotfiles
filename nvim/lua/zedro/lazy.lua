local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not (vim.uv or vim.loop).fs_stat(lazypath) then
  local lazyrepo = "https://github.com/folke/lazy.nvim.git"
  local out = vim.fn.system({ "git", "clone", "--filter=blob:none", "--branch=stable", lazyrepo, lazypath })
  if vim.v.shell_error ~= 0 then
    vim.api.nvim_echo({
      { "Failed to clone lazy.nvim:\n", "ErrorMsg" },
      { out, "WarningMsg" },
      { "\nPress any key to exit..." },
    }, true, {})
    vim.fn.getchar()
    os.exit(1)
  end
end
vim.opt.rtp:prepend(lazypath)

require("lazy").setup({
    { import = 'zedro.plugins' },
    { import = 'zedro.plugins.ui' },
    { import = 'zedro.plugins.ai' },
    { import = 'zedro.plugins.edit' },
    { import = 'zedro.plugins.git' },
    { import = 'zedro.plugins.lsp' },
    { import = 'zedro.plugins.nav' },
    { import = 'zedro.plugins.render' },
  },
  {
    checker = {
      enabled = true,
      notify = false,
      frequency = 86400, -- check for plugin updates once a day, not every hour
    },
    dev = {
      path = function(plugin)
        if plugin.name == "strdl-nvim" then
          return vim.env.HOME .. "/C0D3/STRUDEL/strdl-nvim"
        end
        return vim.env.HOME .. "/projects"
      end,
      patterns = { "PedroZappa/strdl-nvim" },
      fallback = true,
    },
    -- Initialize lazy with dynamic loading of anything in the plugins directory
    change_detection = {
      enabled = true, -- automatically check for config file changes and reload the ui
      notify = false, -- turn off notifications whenever plugin changes are made
    },
  }
)
