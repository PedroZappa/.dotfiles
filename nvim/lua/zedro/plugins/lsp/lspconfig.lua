return {
  "neovim/nvim-lspconfig",
  cmd = { "LspInfo", "LspInstall", "LspStart" },
  event = { "BufReadPre", "BufNewFile" },
  dependencies = {
    -- "hrsh7th/cmp-nvim-lsp",
    { "antosha417/nvim-lsp-file-operations", config = true },
    { "williamboman/mason-lspconfig.nvim" },
  },
  config = function()
    local lsp_zero = require("lsp-zero")

    -- Globally configure all LSP floating preview popups (like hover, signature help, etc)
    local open_floating_preview = vim.lsp.util.open_floating_preview
    function vim.lsp.util.open_floating_preview(contents, syntax, opts, ...)
      opts = opts or {}
      opts.border = opts.border or "rounded" -- Set border to rounded
      return open_floating_preview(contents, syntax, opts, ...)
    end

    -- Change the Diagnostic symbols in the sign column (gutter)
    local signs = { Error = " ", Warn = " ", Hint = "󰠠 ", Info = " " }
    for type, icon in pairs(signs) do
      local hl = "DiagnosticSign" .. type
      vim.fn.sign_define(hl, { text = icon, texthl = hl, numhl = "" })
    end

    -- lsp_attach is where you enable features that only work
    -- if there is a language server active in the file
    local lsp_attach = function(client, bufnr)
      lsp_zero.default_keymaps({ buffer = bufnr })
      local actions = require "telescope.actions"
      local actions_state = require "telescope.actions.state"
      local pickers = require "telescope.pickers"
      local finders = require "telescope.finders"
      local sorters = require "telescope.sorters"
      local dropdown = require "telescope.themes".get_dropdown()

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

      vim.keymap.set('n', 'gs', '<cmd>lua vim.lsp.buf.signature_help()<cr>', opts)
      vim.keymap.set("n", "<leader>lc", function()
        local lc_opts = {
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
        }

        pickers.new(dropdown, lc_opts):find()
      end, { desc = "[L]sp [C]onfig" })
      vim.keymap.set('n', '<leader>gl', '<cmd>lua vim.diagnostic.open_float()<CR>')
      vim.keymap.set('n', '<leader>gdp', '<cmd>lua vim.diagnostic.goto_prev()<CR>')
      vim.keymap.set('n', '<leader>gdn', '<cmd>lua vim.diagnostic.goto_next()<CR>')
      vim.keymap.set('n', '<leader>tds', '<cmd>lua vim.lsp.buf.document_symbol()<CR>')
    end

    local has_blink, blink = pcall(require, "blink.cmp")
    local capabilities = vim.lsp.protocol.make_client_capabilities()
    if has_blink and blink.get_lsp_capabilities then
      capabilities = blink.get_lsp_capabilities(capabilities)
    end

    lsp_zero.extend_lspconfig({
      sign_text = true,
      lsp_attach = lsp_attach,
      capabilities = capabilities,
    })

  end,
  keys = {
    { "<leader>i", "<cmd>LspInfo<CR>",    desc = "Lsp-Zero Info" },
    { "<leader>I", "<cmd>LspInstall<CR>", desc = "Lsp-Zero Install" },
  },
}
