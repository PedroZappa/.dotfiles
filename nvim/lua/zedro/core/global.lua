-- Set leader and localleader
vim.g.mapleader = " "
vim.g.maplocalleader = ","
-- vim.g.maplocalleader = "\\"
vim.g.RTP = vim.split(vim.o.runtimepath, ",")[1]
vim.g.RC = vim.fn.stdpath("config")

-- Set PATH
vim.cmd("set path=.,**")
-- Spell Path
vim.g.spellfile_URL = "http://ftp.vim.org/vim/runtime/spell"

-- Node/Python providers are auto-detected from PATH when needed. Override via
-- NVIM_NODE_HOST_PROG / NVIM_PYTHON3_HOST_PROG instead of scanning PATH on startup.
if vim.env.NVIM_NODE_HOST_PROG then
  vim.g.node_host_prog = vim.env.NVIM_NODE_HOST_PROG
end
if vim.env.NVIM_PYTHON3_HOST_PROG then
  vim.g.python3_host_prog = vim.env.NVIM_PYTHON3_HOST_PROG
end

-- 42 Header Settings (override with USER42 / MAIL42 if needed)
vim.g.user42 = vim.env.USER42 or "zedro"
vim.g.mail42 = vim.env.MAIL42 or "zedro@student.42porto.com"

-- Rest.nvim
vim.g.rest_nvim = {
  -- ...
}
