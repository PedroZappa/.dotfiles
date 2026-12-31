-- Autocommands
--
-- local modes = require("modes")

-- enter Word Processor mode
-- vim.api.nvim_exec([[
-- 	augroup filetype_vim
-- 		autocmd!
-- 		autocmd FileType txt
-- 		call WordProcessor()
-- 	augroup END
-- ]], false)

-- Spelling
--- Enable spell check for .md and .txt files
-- vim.cmd("autocmd BufRead,BufNewFile *.md,*.txt,*.norg setlocal spell")

-- Underline the cursor line; reapply if a colorscheme resets highlights.
local function style_cursor_line()
  vim.cmd("highlight CursorLine gui=underline")
end
style_cursor_line()
vim.api.nvim_create_autocmd("ColorScheme", {
  group = vim.api.nvim_create_augroup("ZedroCursorLine", { clear = true }),
  callback = style_cursor_line,
})

-- Highlight on yank
vim.cmd([[
	augroup YankHighlight
		autocmd!
		autocmd TextYankPost * silent! lua vim.highlight.on_yank()
	augroup end
]])

-- Blink w/ Avante
vim.api.nvim_set_hl(0, 'BlinkCmpKindAvante', { default = false, fg = require('zedro.palette').base.cyan })

-- Turn off cursor when changing buffer
vim.cmd([[
	augroup cursor_off
		autocmd!
		autocmd WinLeave * set nocursorline nocursorcolumn
		autocmd WinEnter * set cursorline cursorcolumn
	augroup END
]])

-- DAP
-- Autocompletion
vim.cmd([[
  augroup ZedroDapRepl
    autocmd!
    autocmd FileType dap-repl lua require('dap.ext.autocompl').attach()
  augroup END
]])

-- disable IBL plugin on Markdown files
vim.api.nvim_create_autocmd({ "FileType" }, {
  pattern = { "markdown" },
  command = "IBLDisable",
})
--
-- Conceal in Neorg
vim.api.nvim_create_autocmd({ "BufEnter", "BufWinEnter" }, {
  pattern = { "*.norg" },
  command = "set conceallevel=3",
})

-- C files
-- vim.api.nvim_create_autocmd("FileType", {
--   pattern = "c",
--   callback = function()
--     vim.bo.expandtab = false
--     vim.bo.tabstop = 2
--     vim.bo.shiftwidth = 2
--     vim.bo.softtabstop = 2
--   end,
-- })

-- Hyprlang LSP
vim.api.nvim_create_autocmd({ "BufEnter", "BufWinEnter" }, {
  pattern = { "*.hl", "hypr*.conf" },
  callback = function()
    vim.lsp.start({
      name = "hyprlang",
      cmd = { "hyprls" },
      root_dir = vim.fn.getcwd(),
    })
  end,
})

-- Keep cwd at the project root so :make, :grep, Telescope and LSPs stay scoped.
vim.api.nvim_create_autocmd("BufEnter", {
  group = vim.api.nvim_create_augroup("ZedroRooter", { clear = true }),
  callback = function(args)
    local buf = args.buf
    if vim.bo[buf].buftype ~= "" then
      return
    end
    local file = vim.api.nvim_buf_get_name(buf)
    if file == "" then
      return
    end
    local root = vim.fs.root(vim.fs.dirname(file), {
      ".git",
      "compile_commands.json",
      "package.json",
      "flake.nix",
      "Cargo.toml",
    })
    if root and root ~= vim.fn.getcwd() then
      vim.cmd("silent cd " .. vim.fn.fnameescape(root))
    end
  end,
})

-- Filetype indentation exceptions to the spaces default in core/options.lua.
local indent_group = vim.api.nvim_create_augroup("ZedroIndent", { clear = true })
vim.api.nvim_create_autocmd("FileType", {
  group = indent_group,
  pattern = "make",
  callback = function()
    vim.bo.expandtab = false
    vim.bo.tabstop = 8
    vim.bo.shiftwidth = 8
    vim.bo.softtabstop = 8
  end,
})
vim.api.nvim_create_autocmd("FileType", {
  group = indent_group,
  pattern = { "c", "cpp" },
  callback = function()
    vim.bo.expandtab = false
    vim.bo.tabstop = 2
    vim.bo.shiftwidth = 2
    vim.bo.softtabstop = 2
  end,
})
