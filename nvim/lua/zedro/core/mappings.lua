local keymap = vim.keymap -- for conciseness

-- General Mappings --
keymap.set({ "n", "v" }, "<Space>", "<Nop>", { silent = true })
keymap.set("n", "gx", function()
  vim.ui.open(vim.fn.expand("<cfile>"))
end, { desc = "Open URL/file under cursor" })

-- Get Help
keymap.set("n", "<leader>h", ":vertical help ", { desc = "Get Help on..." })
keymap.set("n", "<leader>eo", ":vert options<CR>", { desc = "Open Options in a vertical split" })
keymap.set("n", "<leader>mas", ":Man ascii<CR>", { desc = "Get ASCII Man Page" })
-- Diagnostic keymaps
vim.keymap.set("n", "[d", vim.diagnostic.goto_prev)
vim.keymap.set("n", "]d", vim.diagnostic.goto_next)
vim.keymap.set("n", "<leader>q", vim.diagnostic.setloclist)
---- Quickfix keymaps
-- vim.keymap.set("n", "<leader>qf", vim.diagnostic.setloclist, { desc = "Open diagnostic [Q]uickfix list" })
keymap.set("n", "<leader>qo", ":copen<CR>", { desc = "[Q]uickfix : list [O]pen" })
keymap.set("n", "<leader>qf", ":cfirst<CR>", { desc = "[Q]uickfix : jump to [F]irst list item" })
keymap.set("n", "<leader>qn", ":cnext<CR>", { desc = "[Q]uickfix : jump to [N]ext list item" })
keymap.set("n", "<leader>qp", ":cprev<CR>", { desc = "[Q]uickfix : jump to [P]rev list item" })
keymap.set("n", "<leader>ql", ":clast<CR>", { desc = "[Q]uickfix : jump to [L]ast list item" })
keymap.set("n", "<leader>qc", ":cclose<CR>", { desc = "[Q]uickfix : [C]lose" })
-- Clear search highlights
keymap.set("n", "<leader>nh", ":nohl<CR>", { desc = "Clear search highlights" })
-- Change Permissions
keymap.set("n", "<leader>cx", ":!chmod +x %<CR>", { desc = "Make file executable" })
keymap.set("n", "<leader>wf", ":w !sudo tee % >/dev/null<CR>", { desc = "Write Read-only file with sudo" })
-- Diff keymaps
keymap.set("n", "<leader>dp", ":diffput<CR>", { desc = "DIFF : put diff from current to other" })
keymap.set("n", "<leader>dg", ":diffget 1<CR>", { desc = "DIFF : get diff from left (local) during merge" })
keymap.set("n", "<leader>dr", ":diffget 3<CR>", { desc = "DIFF : get diff from right (remote) during merge" })
keymap.set("n", "<leader>d]", "]c", { desc = "DIFF : next diff hunk" })
keymap.set("n", "<leader>d[", "[c", { desc = "DIFF : previous diff hunk" })

-- Buffers
-- Save & Close
keymap.set("n", "<leader>wa", ":wqa<cr>", { desc = "save and close all" })
keymap.set("n", "<leader>wq", ":wq<cr>", { desc = "save and close all" })
keymap.set("i", "jk", "<Esc>", { desc = "esc and save" })
keymap.set("n", "<leader>w", ":wall<CR>", { desc = "save all" })
keymap.set("n", "qf", ":q!<cr>", { desc = "Close current window without saving" })
keymap.set(
  "n",
  "<leader>tf",
  ":!touch %<cr>",
  { silent = true, noremap = true, desc = "touch file to reload observers" }
)
keymap.set("n", "<leader>_", "5<c-w>-", { remap = true, silent = false })
keymap.set("n", "<leader>+", "5<c-w>+", { remap = true, silent = false })
keymap.set("n", "<C-q>", function()
  local buf = vim.api.nvim_get_current_buf()
  if vim.bo[buf].modified then
    vim.notify("Buffer has unsaved changes", vim.log.levels.WARN)
    return
  end
  local prev = vim.fn.bufnr("#")
  if prev ~= -1 and prev ~= buf and vim.api.nvim_buf_is_valid(prev) then
    vim.api.nvim_set_current_buf(prev)
  else
    vim.cmd("enew")
  end
  vim.api.nvim_buf_delete(buf, { force = false })
end, { desc = "Close active buffer" })
keymap.set("n", "<leader>xs", ":clo<CR>", { desc = "Close split" })
keymap.set("n", "<tab>", ":bnext<CR>", { desc = "Next buffer" })
keymap.set("n", "<S-Tab>", ":bprevious<CR>", { desc = "Previous buffer" })

-- Windows
-- Resizing window
keymap.set("n", "<C-left>", "<C-w><", { desc = "Narrow window" })
keymap.set("n", "<C-right>", "<C-w>>", { desc = "Widen window" })
-- Splitting windows
keymap.set("n", "<leader>vs", ":vsplit<CR>", { desc = "Vertical split" })
keymap.set("n", "<leader>hs", ":split<CR>", { desc = "Horizontal split" })
-- Navigation
keymap.set("n", "<c-u>", "<c-u>zz", { desc = "Page Up and Center Cursor" })
keymap.set("n", "<c-d>", "<c-d>zz", { desc = "Page Down and Center Cursor" })
keymap.set("n", "<BS>", "^", { desc = "Move to first non-whitespace char of line" })
keymap.set("v", "<S-PageDown>", ":m '>+1<CR>gv=gv", { desc = "Move Line Down in Visual Mode" })
keymap.set("v", "<S-PageUp>", ":m '<-2<CR>gv=gv", { desc = "Move Line Up in Visual Mode" })
-- Navigate Search Results
keymap.set("n", "n", "nzzzv")
keymap.set("n", "N", "Nzzzv")

-- LSP
-- Disable/Enable LSP
keymap.set("n", "<leader>ld", ":LspStop<CR>", { desc = "Disable LSP" })
keymap.set("n", "<leader>le", ":LspStart<CR>", { desc = "Enable LSP" })

-- Terminals
keymap.set("t", "<Esc><Esc>", "<C-\\><C-n>", { desc = "Exit terminal" })
keymap.set("t", "<A-m>", "<C-\\><C-n><A-m>", { noremap = true, silent = true })
keymap.set("n", "<leader>Tsv", ":vsp term://", { desc = "Open terminal", noremap = true, silent = false })
keymap.set("n", "<leader>Tsh", ":sp term://", { desc = "Open terminal", noremap = true, silent = false })
-- Exec Command lines
keymap.set("n", "<leader>ex", ":.w !bash -e<CR>", { desc = "Execute current line and output to command line" })
keymap.set("n", "<leader>eX", ":%w !bash -e<CR>", { desc = "Execute all lines and output to command line" })
keymap.set(
  "n",
  "<leader>el",
  ":.!bash -e<CR>",
  { desc = "Execute current line & replace w/ result", noremap = true, silent = false }
)
keymap.set("n", "<leader>eL", ":% !bash %<CR>", { desc = "Execute all lines & replace w/ result" })

keymap.set("n", "<leader>bm", function()
  vim.fn.system("bear -- make")
  vim.cmd("write")
end, { desc = "Run bare -- make command and write current buffer" })

-- Editing
-- Toggle Relative numbers
keymap.set("n", "<leader>rl", ":set relativenumber!<CR>", { desc = "Toggle relative numbers" })
-- Selecting
keymap.set("n", "<leader>L", "vg_", { desc = "select to end of line" })
keymap.set("n", "<leader>sa", "ggVG", { desc = "Select all" })
keymap.set("n", "<leader>sap", "ggVGp", { desc = "Select all & paste" })
keymap.set("n", "<leader>gp", "`[v`]", { desc = "Select last pasted text" })
-- Move text up and down
keymap.set("v", "J", ":m '>+1<CR>gv=gv")
keymap.set("v", "K", ":m '<-2<CR>gv=gv")
-- Join
keymap.set("n", "J", "mzJ`z", { desc = "Join lines w/out spaces" })
-- Search & Replace Scripts
keymap.set(
  "n",
  "<leader>sr",
  ":%s/\\<<C-r><C-w>\\>/<C-r><C-w>/gI<Left><Left><Left>",
  { desc = "Replace word from whole file" }
)

local function replace_symbol_in_workspace()
  local old_symbol = vim.fn.input("Replace symbol: ")
  if old_symbol == "" then
    print("No symbol provided!")
    return
  end
  local new_symbol = vim.fn.input("With: ")
  if new_symbol == "" then
    print("No replacement provided!")
    return
  end
  local file_pattern = vim.fn.input("Files: (eg. **/*.c) ")
  if file_pattern == "" then
    print("No file pattern provided!")
    return
  end
  vim.cmd(":args " .. file_pattern)
  vim.api.nvim_exec2(":argdo %s/\\<" .. old_symbol .. "\\>/" .. new_symbol .. "/gc | update", { output = true })
  -- Print a message confirming completion
  print("Replaced '" .. old_symbol .. "' with '" .. new_symbol .. "' in the workspace.")
end
keymap.set("n", "<leader>srs", replace_symbol_in_workspace, { desc = "Replace symbol in workspace" })

-- Toggle the quote pair around the cursor (' -> " -> ` -> ')
keymap.set("n", "<leader>tq", function()
  local line = vim.api.nvim_get_current_line()
  local col = vim.api.nvim_win_get_cursor(0)[2] + 1
  local next_quote = { ["'"] = '"', ['"'] = "`", ["`"] = "'" }
  local open_pos, quote
  for i = col, 1, -1 do
    local c = line:sub(i, i)
    if next_quote[c] and (i == 1 or line:sub(i - 1, i - 1) ~= "\\") then
      open_pos, quote = i, c
      break
    end
  end
  if not open_pos then
    vim.notify("No quote before cursor", vim.log.levels.WARN)
    return
  end
  local close_pos
  for i = open_pos + 1, #line do
    local c = line:sub(i, i)
    if c == quote and line:sub(i - 1, i - 1) ~= "\\" then
      close_pos = i
      break
    end
  end
  if not close_pos then
    vim.notify("No matching closing quote", vim.log.levels.WARN)
    return
  end
  local replacement = next_quote[quote]
  local new_line = line:sub(1, open_pos - 1)
    .. replacement
    .. line:sub(open_pos + 1, close_pos - 1)
    .. replacement
    .. line:sub(close_pos + 1)
  vim.api.nvim_set_current_line(new_line)
end, { desc = "Toggle quote style" })

-- PATH OPERATIONS --
-- vim.keymap.set(
--   "n",
--   "<leader>cpf",
--   ':let @+ = expand("%:p")<cr>:lua print("Copied path to: " .. vim.fn.expand("%:p"))<cr>',
--   { desc = "Copy current file name and path", silent = false }
-- )

-- GREATEST MAPPING EVER : djunho
-- preserves the buffer when pasting over a highlighted selection
keymap.set("x", "<leader>p", [["_dP]])
-- THE OTHER GREATEST MAPPING EVER : asbjornHaland
-- Yank to the clipboard
keymap.set({ "n", "v" }, "<leader>y", [["+y]])
keymap.set("n", "<leader>Y", [["+Y]])

-- Trim Trailing blanks
keymap.set("n", "<leader>trm", ":%s/\\s\\+$//e<CR>", { desc = "Trim trailing blanks" })

-- Clear Highlights
keymap.set("n", "<Esc>", ":nohl<CR>", { desc = "Clear search highlights" })

-- Completion
-- Turn on/off completion
-- vim.keymap.set("n", "<leader>p", '<cmd>lua require("cmp").setup { enabled = true }<cr>', { desc = "Enable completion" })
-- vim.keymap.set(
--   "n",
--   "<leader>P",
--   '<cmd>lua require("cmp").setup { enabled = false }<cr>',
--   { desc = "Disable completion" }
-- )

-- Open in Browser
keymap.set("n", "<leader>W", ":lua vim.ui.open(vim.fn.expand('%'))<CR>", { desc = "Open in [W]eb Browser" })

-- Plugins
-- Undotree mappings
keymap.set("n", "<leader>u", ":UndotreeToggle<CR>", { desc = "Undotree Toggle" })
-- Git
keymap.set("n", "<leader>gv", ":BlameToggle virtual<CR>")
-- Markdown Preview
keymap.set("n", "<leader>mp", ":MarkdownPreview<CR>", { desc = "Markdown Preview" })
-- nvim-cheat
keymap.set("n", "<leader>ch", ":Cheat<CR>", { desc = "Cheat Sheet" })
keymap.set("n", "<leader>cl", ":CheatList<CR>", { desc = "Cheat Sheet List" })
keymap.set("n", "<leader>cwc", ":CheatWithoutComments<CR>", { desc = "Cheat Sheet w/out Comments" })

-- compilin
keymap.set("n", "<leader>mk", ":vertical terminal make<CR>G", { desc = "Run Make on current dir" })

--
-- Scripts
--
keymap.set("n", "<leader>ccc", function()
  vim.fn.jobstart({
    vim.fn.expand("~/.dotfiles/scripts/autocompile.sh"),
    vim.fn.expand("%"),
  }, { detach = true })
end, { desc = "Run autocompile.sh Script" })

-- Parrot Crash
keymap.set(
  "n",
  "<leader>pl",
  ":term curl parrot.live<CR>:set nonu<CR>:set nornu<CR>:vs<CR>"
    .. ":term curl parrot.live<CR>:set nonu<CR>:set nornu<CR>:spl<CR><C-w>2h"
    .. ":term curl parrot.live<CR>:set nonu<CR>:set nornu<CR>:spl<CR>"
    .. ':term curl parrot.live<CR>:set winbar=""<CR>:set nonu<CR>:set nornu<CR>',
  { desc = "Parrot Party!!!" }
)

-- Hardtime
local function toggle_hardmode()
  require("hardtime").toggle()
  require("precognition").toggle()
end
keymap.set("n", "<leader>ht", toggle_hardmode, { desc = "Toggle Hardmode" })

-----------------
------ Git ------
-----------------
vim.keymap.set("n", "<leader>ga", function()
  local Menu = require("nui.menu")
  local menu_items = {
    Menu.item("🚀 LazyGit", { id = "lazygit" }),
    Menu.item("📝 Generate Git Commit", { id = "commit" }),
    Menu.item("📊 Generate Summary of Commits since last PR", { id = "pr_logs" }),
  }

  local menu = Menu({
    position = "50%",
    size = {
      width = 60,
      height = 3,
    },
    border = {
      style = "rounded",
      text = {
        top = " Git Actions ",
        top_align = "center",
      },
    },
    win_options = {
      winhighlight = "Normal:Normal,FloatBorder:FloatBorder",
    },
  }, {
    lines = menu_items,
    max_width = 60,
    keymap = {
      focus_next = { "j", "<Down>", "<Tab>" },
      focus_prev = { "k", "<Up>", "<S-Tab>" },
      close = { "<Esc>", "<C-c>" },
      submit = { "<CR>", "<Space>" },
    },
    on_submit = function(item)
      if item.id == "lazygit" then
        vim.cmd("LazyGit")
      elseif item.id == "commit" then
        require("zedro.funkz.commiter").commit()
      elseif item.id == "pr_logs" then
        require("zedro.funkz.puller").view_pr_logs()
      end
    end,
  })

  menu:mount()
end, { desc = "Git Actions" })

-----------------
---- Doxygen ----
-----------------
vim.keymap.set("n", "<leader>gD", function()
  local Menu = require("nui.menu")
  local menu_items = {
    Menu.item("Generate Defgrouper", { id = "defgrouper" }),
    Menu.item("Generate New Comments", { id = "new_comments" }),
    Menu.item("Generate Updated Comments", { id = "update_comments" }),
    Menu.item("Generate Cross-References", { id = "cross_ref" }),
    Menu.item("Generate Separator", { id = "separator" }),
  }

  local menu = Menu({
    position = "50%",
    size = {
      width = 40,
      height = 5,
    },
    border = {
      style = "rounded",
      text = {
        top = " Doxygen Actions ",
        top_align = "center",
      },
    },
    win_options = {
      winhighlight = "Normal:Normal,FloatBorder:FloatBorder",
    },
  }, {
    lines = menu_items,
    max_width = 40,
    keymap = {
      focus_next = { "j", "<Down>", "<Tab>" },
      focus_prev = { "k", "<Up>", "<S-Tab>" },
      close = { "<Esc>", "<C-c>" },
      submit = { "<CR>", "<Space>" },
    },
    on_submit = function(item)
      if item.id == "defgrouper" then
        require("zedro.funkz.doxygen").doxygen_defgrouper()
      elseif item.id == "new_comments" then
        require("zedro.funkz.doxygen").document()
      elseif item.id == "update_comments" then
        require("zedro.funkz.doxygen").update()
      elseif item.id == "cross_ref" then
        require("zedro.funkz.doxygen").cross_reference()
      elseif item.id == "separator" then
        require("zedro.funkz.commenter").add_boxed_comment()
      end
    end,
  })

  menu:mount()
end, { desc = "Doxygen Actions" })


--[[
  All other user keymaps are consolidated below, grouped by plugin/feature.
  Plugin specs keep only setup options and lazy-load triggers (cmd/event).
]]

local Snacks = require("snacks")

---------------------------------
---- Navigation & File Trees ----
---------------------------------
-- NeoTree
keymap.set("n", "\\", ":Neotree toggle<cr>", { desc = "Open NeoTree" })
keymap.set("n", "<leader>gn", ":Neotree float git_status git_base=main<cr>", { desc = "Get Git Status NeoTree" })
keymap.set("n", "<leader>tds", ":Neotree document_symbols<cr>", { desc = "Get Document Symbols NeoTree" })
-- Oil
keymap.set("n", "-", "<CMD>Oil --float<CR>", { desc = "Open parent directory" })
-- Ranger
keymap.set("n", "<leader>ef", "", {
  noremap = true,
  callback = function()
    require("ranger-nvim").open(true)
  end,
})
-- nvim-ufo
keymap.set("n", "zR", function()
  require("ufo").openAllFolds()
end, { desc = "Open all folds" })
keymap.set("n", "zC", function()
  require("ufo").closeAllFolds()
end, { desc = "Close all folds" })
-- todo-comments
keymap.set("n", "]t", function()
  require("todo-comments").jump_next()
end, { desc = "Next todo comment" })
keymap.set("n", "[t", function()
  require("todo-comments").jump_prev()
end, { desc = "Previous todo comment" })
-- nvim-devdocs
keymap.set("n", "<leader>dd", ":DevdocsOpenCurrentFloat<CR>", { desc = "Open devdocs" })
-- 42header
keymap.set("n", "<F1>", ":StdHeader<CR>", { desc = "Insert 42 header" })
keymap.set("n", "<leader>42", ":StdHeader<CR>", { desc = "Insert 42 header" })
-- NeoColumn
keymap.set("n", "<leader>nc", "<cmd>ToggleNeoColumn<cr>", { noremap = true, silent = true, desc = "Toggle NeoColumn" })

-------------------------------------
---- Editing, Colors & Utilities ----
-------------------------------------
-- Comment.nvim
keymap.set(
  "v",
  "<leader>/",
  "<ESC><cmd>lua require('Comment.api').toggle.linewise(vim.fn.visualmode())<CR>",
  { desc = "Toggle Comment" }
)
-- easycolor
keymap.set("n", "<C-c>", "<cmd>EasyColor<cr>", { desc = "Color Picker" })
-- ccc
keymap.set("n", "<leader>ccp", ":CccPick<CR>", { silent = true, desc = "Pick color" })
keymap.set("n", "<leader>ccr", ":CccConvert<CR>", { silent = true, desc = "Convert color" })
-- Twilight
keymap.set("n", "<leader>tl", ":Twilight<CR>", { desc = "Toggle Twilight" })
-- Cloak
keymap.set("n", "<leader>ct", ":CloakToggle<CR>", { desc = "Toggle Privacy Cloak" })
-- nvim-cokeline
keymap.set("n", "<leader>bp", function()
  require("cokeline.mappings").pick("focus")
end, { desc = "Pick a buffer to focus" })
-- FTerm
keymap.set("n", "<leader>tt", '<CMD>lua require("FTerm").toggle()<CR>')
keymap.set("t", "<leader>tt", '<C-\\><C-n><CMD>lua require("FTerm").toggle()<CR>')
-- nvim-lint
keymap.set("n", "<leader>ll", function()
  require("lint").try_lint()
end, { desc = "Trigger linting for current file" })
-- Norminette
keymap.set("n", "<leader>nrm", ":NorminetteToggle<CR>", { desc = "Run Norminette" })
-- lsp-zero
keymap.set("n", "<leader>i", "<cmd>LspInfo<CR>", { desc = "Lsp-Zero Info" })
keymap.set("n", "<leader>I", "<cmd>LspInstall<CR>", { desc = "Lsp-Zero Install" })
-- LSP / diagnostics (previously installed in lsp_attach)
keymap.set("n", "gs", "<cmd>lua vim.lsp.buf.signature_help()<cr>")
keymap.set("n", "<leader>gdp", "<cmd>lua vim.diagnostic.goto_prev()<CR>")
keymap.set("n", "<leader>gdn", "<cmd>lua vim.diagnostic.goto_next()<CR>")
keymap.set("n", "<leader>lc", function()
  local actions = require("telescope.actions")
  local actions_state = require("telescope.actions.state")
  local pickers = require("telescope.pickers")
  local finders = require("telescope.finders")
  local sorters = require("telescope.sorters")
  local dropdown = require("telescope.themes").get_dropdown()
  local cmd = { "fd", "-uu", "--type", "f", "--color", "never", "compile_commands.json" }

  local function enter(prompt_bufnr)
    local selected = actions_state.get_selected_entry()
    vim.fn.delete("compile_commands.json")
    vim.system({ "ln", "-s", selected[1], "." }, { text = true })
    vim.cmd("LspRestart")
    actions.close(prompt_bufnr)
  end

  local function next_color(prompt_bufnr)
    actions.move_selection_next(prompt_bufnr)
  end

  local function prev_color(prompt_bufnr)
    actions.move_selection_previous(prompt_bufnr)
  end

  pickers.new(dropdown, {
    finder = finders.new_oneshot_job(cmd, {}),
    sorter = sorters.get_generic_fuzzy_sorter({}),
    attach_mappings = function(prompt_bufnr, map)
      map("i", "<CR>", enter)
      map("i", "<C-j>", next_color)
      map("i", "<C-k>", prev_color)
      map("n", "<CR>", enter)
      map("n", "<C-j>", next_color)
      map("n", "<C-k>", prev_color)
      return true
    end,
  }):find()
end, { desc = "[L]sp [C]onfig" })

---------------
---- Trouble ----
---------------
keymap.set("n", "<leader>xx", "<cmd>Trouble diagnostics toggle<cr>", { desc = "Diagnostics (Trouble)" })
keymap.set("n", "<leader>td", "<cmd>Trouble diagnostics toggle filter.buf=0<cr>", { desc = "Buffer Diagnostics (Trouble)" })
keymap.set("n", "<leader>ts", "<cmd>Trouble symbols toggle focus=false<cr>", { desc = "Symbols (Trouble)" })
keymap.set("n", "<leader>tdr", "<cmd>Trouble lsp toggle focus=false win.position=right<cr>", { desc = "LSP Definitions / references / ... (Trouble)" })
keymap.set("n", "<leader>xL", "<cmd>Trouble loclist toggle<cr>", { desc = "Location List (Trouble)" })
keymap.set("n", "<leader>xQ", "<cmd>Trouble qflist toggle<cr>", { desc = "Quickfix List (Trouble)" })

--------------
---- Flash ----
--------------
keymap.set("n", "s", function()
  require("flash").jump()
end, { desc = "Flash" })
keymap.set("x", "s", function()
  require("flash").jump()
end, { desc = "Flash" })
keymap.set("o", "s", function()
  require("flash").jump()
end, { desc = "Flash" })
keymap.set("n", "S", function()
  require("flash").treesitter()
end, { desc = "Flash Treesitter" })
keymap.set("x", "S", function()
  require("flash").treesitter()
end, { desc = "Flash Treesitter" })
keymap.set("o", "S", function()
  require("flash").treesitter()
end, { desc = "Flash Treesitter" })
keymap.set("o", "r", function()
  require("flash").remote()
end, { desc = "Remote Flash" })
keymap.set("o", "R", function()
  require("flash").treesitter_search()
end, { desc = "Treesitter Search" })
keymap.set("x", "R", function()
  require("flash").treesitter_search()
end, { desc = "Treesitter Search" })
keymap.set("c", "<c-s>", function()
  require("flash").toggle()
end, { desc = "Toggle Flash Search" })

------------------
---- Multicursors ----
------------------
local multicursor_maps = {
  { { "n", "x" }, "<C-j>", "<Cmd>MultipleCursorsAddDown<CR>", "Add cursor and move down" },
  { { "n", "x" }, "<C-k>", "<Cmd>MultipleCursorsAddUp<CR>", "Add cursor and move up" },
  { { "n", "i", "x" }, "<C-Up>", "<Cmd>MultipleCursorsAddUp<CR>", "Add cursor and move up" },
  { { "n", "i", "x" }, "<C-Down>", "<Cmd>MultipleCursorsAddDown<CR>", "Add cursor and move down" },
  { { "n", "i" }, "<C-LeftMouse>", "<Cmd>MultipleCursorsMouseAddDelete<CR>", "Add or remove cursor" },
  { { "n", "x" }, "<Leader>a", "<Cmd>MultipleCursorsAddMatches<CR>", "Add cursors to cword" },
  { { "n", "x" }, "<Leader>A", "<Cmd>MultipleCursorsAddMatchesV<CR>", "Add cursors to cword in previous area" },
  { { "n", "x" }, "<Leader>d", "<Cmd>MultipleCursorsAddJumpNextMatch<CR>", "Add cursor and jump to next cword" },
  { { "n", "x" }, "<Leader>D", "<Cmd>MultipleCursorsJumpNextMatch<CR>", "Jump to next cword" },
  { { "n", "x" }, "<Leader>l", "<Cmd>MultipleCursorsLock<CR>", "Lock virtual cursors" },
}
for _, m in ipairs(multicursor_maps) do
  keymap.set(m[1], m[2], m[3], { desc = m[4] })
end

------------------------
---- Git & AI tools ----
------------------------
keymap.set("n", "<leader>ggg", "<cmd>LazyGit<cr>", { desc = "LazyGit" })
keymap.set(
  { "n", "v" },
  "<leader>oo",
  ":<c-u>lua require('ollama').prompt()<cr>",
  { desc = "ollama prompt" }
)
keymap.set(
  { "n", "v" },
  "<leader>oG",
  ":<c-u>lua require('ollama').prompt('Generate_Code')<cr>",
  { desc = "ollama Generate Code" }
)

---------------
---- Snacks ----
---------------
local snacks_maps = {
  -- Top Pickers & Explorer
  { "<leader><space>", function() Snacks.picker.smart() end, "Smart Find Files" },
  { "<leader>,", function() Snacks.picker.buffers() end, "Buffers" },
  { "<leader>/", function() Snacks.picker.grep() end, "Grep" },
  { "<leader>:", function() Snacks.picker.command_history() end, "Command History" },
  { "<leader>n", function() Snacks.notifier.show_history() end, "Notification History" },
  { "<leader>e", function() Snacks.explorer() end, "File Explorer" },
  -- find
  { "<leader>fb", function() Snacks.picker.buffers() end, "Buffers" },
  { "<leader>fc", function() Snacks.picker.files({ cwd = vim.fn.stdpath("config") }) end, "Find Config File" },
  { "<leader>ff", function() Snacks.picker.files() end, "Find Files" },
  { "<leader>fg", function() Snacks.picker.git_files() end, "Find Git Files" },
  { "<leader>fp", function() Snacks.picker.projects() end, "Projects" },
  { "<leader>fr", function() Snacks.picker.recent() end, "Recent" },
  -- git
  { "<leader>gb", function() Snacks.picker.git_branches() end, "Git Branches" },
  { "<leader>gl", function() Snacks.picker.git_log() end, "Git Log" },
  { "<leader>gL", function() Snacks.picker.git_log_line() end, "Git Log Line" },
  { "<leader>gs", function() Snacks.picker.git_status() end, "Git Status" },
  { "<leader>gS", function() Snacks.picker.git_stash() end, "Git Stash" },
  { "<leader>gd", function() Snacks.picker.git_diff() end, "Git Diff (Hunks)" },
  { "<leader>gf", function() Snacks.picker.git_log_file() end, "Git Log File" },
  -- grep
  { "<leader>sb", function() Snacks.picker.lines() end, "Buffer Lines" },
  { "<leader>sB", function() Snacks.picker.grep_buffers() end, "Grep Open Buffers" },
  { "<leader>sg", function() Snacks.picker.grep() end, "Grep" },
  { "<leader>sw", function() Snacks.picker.grep_word() end, "Visual selection or word", mode = { "n", "x" } },
  -- search
  { '<leader>s"', function() Snacks.picker.registers() end, "Registers" },
  { "<leader>s/", function() Snacks.picker.search_history() end, "Search History" },
  { "<leader>sa", function() Snacks.picker.autocmds() end, "Autocmds" },
  { "<leader>sc", function() Snacks.picker.command_history() end, "Command History" },
  { "<leader>sC", function() Snacks.picker.commands() end, "Commands" },
  { "<leader>sd", function() Snacks.picker.diagnostics() end, "Diagnostics" },
  { "<leader>sD", function() Snacks.picker.diagnostics_buffer() end, "Buffer Diagnostics" },
  { "<leader>sh", function() Snacks.picker.help() end, "Help Pages" },
  { "<leader>sH", function() Snacks.picker.highlights() end, "Highlights" },
  { "<leader>si", function() Snacks.picker.icons() end, "Icons" },
  { "<leader>sj", function() Snacks.picker.jumps() end, "Jumps" },
  { "<leader>sk", function() Snacks.picker.keymaps() end, "Keymaps" },
  { "<leader>sl", function() Snacks.picker.loclist() end, "Location List" },
  { "<leader>sm", function() Snacks.picker.marks() end, "Marks" },
  { "<leader>sM", function() Snacks.picker.man() end, "Man Pages" },
  { "<leader>sp", function() Snacks.picker.lazy() end, "Search for Plugin Spec" },
  { "<leader>sq", function() Snacks.picker.qflist() end, "Quickfix List" },
  { "<leader>sR", function() Snacks.picker.resume() end, "Resume" },
  { "<leader>su", function() Snacks.picker.undo() end, "Undo History" },
  { "<leader>uC", function() Snacks.picker.colorschemes() end, "Colorschemes" },
  -- LSP
  { "gd", function() Snacks.picker.lsp_definitions() end, "Goto Definition" },
  { "gD", function() Snacks.picker.lsp_declarations() end, "Goto Declaration" },
  { "gr", function() Snacks.picker.lsp_references() end, "References", nowait = true },
  { "gI", function() Snacks.picker.lsp_implementations() end, "Goto Implementation" },
  { "gy", function() Snacks.picker.lsp_type_definitions() end, "Goto T[y]pe Definition" },
  { "<leader>ss", function() Snacks.picker.lsp_symbols() end, "LSP Symbols" },
  { "<leader>sS", function() Snacks.picker.lsp_workspace_symbols() end, "LSP Workspace Symbols" },
  -- Other
  { "<leader>z", function() Snacks.zen() end, "Toggle Zen Mode" },
  { "<leader>Z", function() Snacks.zen.zoom() end, "Toggle Zoom" },
  { "<leader>.", function() Snacks.scratch() end, "Toggle Scratch Buffer" },
  { "<leader>S", function() Snacks.scratch.select() end, "Select Scratch Buffer" },
  { "<leader>bd", function() Snacks.bufdelete() end, "Delete Buffer" },
  { "<leader>cR", function() Snacks.rename.rename_file() end, "Rename File" },
  { "<leader>gB", function() Snacks.gitbrowse() end, "Git Browse", mode = { "n", "v" } },
  { "<leader>gg", function() Snacks.lazygit() end, "Lazygit" },
  { "<leader>un", function() Snacks.notifier.hide() end, "Dismiss All Notifications" },
  { "<c-/>", function() Snacks.terminal() end, "Toggle Terminal" },
  { "<c-_>", function() Snacks.terminal() end, "which_key_ignore" },
  { "]]", function() Snacks.words.jump(vim.v.count1) end, "Next Reference", mode = { "n", "t" } },
  { "[[", function() Snacks.words.jump(-vim.v.count1) end, "Prev Reference", mode = { "n", "t" } },
  {
    "<leader>N",
    function()
      Snacks.win({
        file = vim.api.nvim_get_runtime_file("doc/news.txt", false)[1],
        width = 0.6,
        height = 0.6,
        wo = {
          spell = false,
          wrap = false,
          signcolumn = "yes",
          statuscolumn = " ",
          conceallevel = 3,
        },
      })
    end,
    "Neovim News",
  },
}
for _, m in ipairs(snacks_maps) do
  keymap.set(m.mode or "n", m[1], m[2], { desc = m[3], nowait = m.nowait })
end

-- Snacks toggles (:map preserves which-key icon integration)
Snacks.toggle.option("spell", { name = "Spelling" }):map("<leader>us")
Snacks.toggle.option("wrap", { name = "Wrap" }):map("<leader>uw")
Snacks.toggle.option("relativenumber", { name = "Relative Number" }):map("<leader>uL")
Snacks.toggle.diagnostics():map("<leader>ud")
Snacks.toggle.line_number():map("<leader>ul")
Snacks.toggle
  .option("conceallevel", { off = 0, on = vim.o.conceallevel > 0 and vim.o.conceallevel or 2 })
  :map("<leader>uc")
Snacks.toggle.treesitter():map("<leader>uT")
Snacks.toggle.option("background", { off = "light", on = "dark", name = "Dark Background" }):map("<leader>ub")
Snacks.toggle.inlay_hints():map("<leader>uh")
Snacks.toggle.indent():map("<leader>ug")
Snacks.toggle.dim():map("<leader>uD")
-- vim-maximizer (intentionally takes <leader>sm over Snacks' Marks picker)
keymap.set("n", "<leader>sm", "<cmd>MaximizerToggle<CR>", { desc = "Maximize/minimize a split" })

-----------------
---- nvim-dap ----
-----------------
local dap_session_keys_enabled = false
local dap_session_keys = {
  { "<C-C>", function() require("dap").continue() end, "DAP: Continue" },
  { "<C-s>", function() require("dap").step_into() end, "DAP: Step Into" },
  { "<C-n>", function() require("dap").step_over() end, "DAP: Step Over" },
  { "<C-o>", function() require("dap").step_out() end, "DAP: Step Out" },
  { "<C-p>", function() require("dap").step_back() end, "DAP: Step Back" },
  { "<leader>rd", function() require("dap").restart() end, "DAP: Restart" },
  {
    "<leader>B",
    function()
      require("dap").set_breakpoint(nil, nil, vim.fn.input("DAP: Breakpoint condition: "))
    end,
    "DAP: Set breakpoint w/ message",
  },
  { "<leader>dgb", function() require("dap").run_to_cursor() end, "DAP: Run to cursor" },
  {
    "<leader>d?",
    function()
      require("dapui").eval(nil, { enter = true })
    end,
    "DAP: Evaluate expression under cursor",
  },
  { "<leader>dl", function() require("dap").run_last() end, "DAP: Run last" },
  {
    "v",
    function()
      require("dap.ui.widgets").hover()
    end,
    "",
  },
  {
    "<leader>df",
    function()
      local widgets = require("dap.ui.widgets")
      widgets.center_float(widgets.frames)
    end,
    "",
  },
  {
    "<leader>ds",
    function()
      local widgets = require("dap.ui.widgets")
      widgets.center_float(widgets.scopes)
    end,
    "",
  },
}

local function toggle_dap_keys()
  dap_session_keys_enabled = not dap_session_keys_enabled
  for _, k in ipairs(dap_session_keys) do
    if dap_session_keys_enabled then
      keymap.set("n", k[1], k[2], { desc = k[3] })
    else
      pcall(keymap.del, "n", k[1])
    end
  end
end

keymap.set("n", "<C-\\>", function()
  require("dapui").toggle()
end, { desc = "DAP: Check last session results" })
keymap.set("n", "<leader>tdk", toggle_dap_keys, { desc = "DAP: Toggle DAP keybinds" })
keymap.set("n", "<leader>b", function()
  require("dap").toggle_breakpoint()
end, { desc = "DAP: Toggle breakpoint" })
keymap.set("n", "<A-\\>", function()
  require("zedro.funkz.dap").start_with_args()
end, { desc = "DAP: Start w/ Args" })
keymap.set("n", "<leader>pdo", function()
  if vim.bo.filetype == "python" then
    vim.api.nvim_command("PyrightOrganizeImports")
  end
end, { desc = "DAP: Organize Imports" })
keymap.set("n", "<leader>pdc", function()
  if vim.bo.filetype == "python" then
    require("dap-python").test_class()
  end
end, { desc = "DAP: Debug python class" })
keymap.set("n", "<leader>pdm", function()
  if vim.bo.filetype == "python" then
    require("dap-python").test_method()
  end
end, { desc = "DAP: Debug python method" })
keymap.set("n", "<leader>pds", function()
  if vim.bo.filetype == "python" then
    require("dap-python").debug_selection()
  end
end, { desc = "DAP: Debug python selection" })

return { toggle_dap_keys = toggle_dap_keys }
