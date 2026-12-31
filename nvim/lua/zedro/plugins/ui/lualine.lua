return {
  "nvim-lualine/lualine.nvim",
  dependencies = { "nvim-tree/nvim-web-devicons" },
  config = function()
    local lualine = require("lualine")
    local lazy_status = require("lazy.status") -- to configure lazy pending updates count
    local virtual_env = function()
      -- only show virtual env for Python
      if vim.bo.filetype ~= "python" then
        return ""
      end
      local conda_env = os.getenv("CONDA_DEFAULT_ENV")
      local venv_path = os.getenv("VIRTUAL_ENV")
      if venv_path == nil then
        if conda_env == nil then
          return ""
        else
          return string.format("%s (conda)", conda_env)
        end
      else
        local venv_name = vim.fn.fnamemodify(venv_path, ":t")
        return string.format("%s (venv)", venv_name)
      end
    end

    -- New Nix shell function
    local nix_shell = function()
      -- Check if we're in a Nix shell by looking for NIX_PATH or IN_NIX_SHELL env vars
      if os.getenv("IN_NIX_SHELL") then
        local shell_name = os.getenv("name") or "nix"
        return string.format("❄ %s", shell_name) -- Using snowflake emoji for Nix
      end
      return ""
    end

    -- OLLAMA
    -- Define the Ollama component
    local ollama_component = {
      function()
        -- Get the current status from the ollama module
        local ollama_status = require("ollama").status()
        -- Define two icons (feel free to change these)
        local icons = {
          "󱙺", -- nf-md-robot-outline
          "󰚩", -- nf-md-robot
        }
        if ollama_status == "IDLE" then
          return icons[1]
        elseif ollama_status == "WORKING" then
          -- simple animation based on seconds
          return icons[(os.date("%S") % #icons) + 1]
        end
      end,
      cond = function()
        -- Check if the external executable is present and the module is available
        -- Option 1: Check for executable in the system
        if vim.fn.executable("ollama") ~= 1 then
          return false
        end
        -- Option 2: Check that the module can be required without error
        local ok, ollama = pcall(require, "ollama")
        if not ok or ollama.status() == nil then
          return false
        end
        return true
      end,
    }

    local palette = require("zedro.palette")
    local b, a = palette.base, palette.accent

    -- stylua: ignore
    local colors = {
      blue   = b.purple,
      cyan   = b.cyan,
      black  = a.surface,
      white  = b.fg,
      red    = b.red,
      violet = a.purple,
      grey   = a.selection,
    }

    local bubbles_theme = {
      normal = {
        a = { fg = colors.black, bg = colors.violet },
        b = { fg = colors.white, bg = colors.grey },
        c = { fg = colors.white },
      },

      insert = { a = { fg = colors.black, bg = a.green } },
      visual = { a = { fg = colors.black, bg = b.pink } },
      replace = { a = { fg = colors.black, bg = colors.red } },

      inactive = {
        a = { fg = b.white, bg = colors.black },
        b = { fg = b.white, bg = colors.black },
        c = { fg = b.white },
      },
    }

    lualine.setup({
      options = {
        theme = bubbles_theme,
        -- component_separators = { left = "", right = "" },
        -- component_separators = { left = '⵰', right = '⵰' },
        component_separators = { left = "", right = "" },
        -- section_separators = { left = "", right = "" },
        -- section_separators = { left = '', right = '' },
        section_separators = { left = "", right = "" },
        disabled_filetypes = {
          statusline = {},
          winbar = {},
        },
        ignore_focus = {},
        always_divide_middle = true,
        globalstatus = false,
        refresh = {
          statusline = 1000,
          tabline = 1000,
          winbar = 1000,
        },
      },
      sections = {
        -- Left side
        lualine_a = {
          { "mode" },
        },
        lualine_b = { "branch", "diff", "diagnostics" },
        lualine_c = {
          {
            require("noice").api.statusline.mode.get,
            cond = require("noice").api.statusline.mode.has,
            color = { fg = b.orange },
          },
          { virtual_env, color = { fg = a.yellow } },
          { nix_shell,   color = { fg = b.cyan } },
          ollama_component,
          {
            "lsp_status",
            icon = "", -- f013
            symbols = {
              -- Standard unicode symbols to cycle through for LSP progress:
              spinner = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" },
              -- Standard unicode symbol for when LSP is done:
              done = "✓",
              -- Delimiter inserted between LSP names:
              separator = " ",
            },
            -- List of LSP names to ignore (e.g., `null-ls`):
            ignore_lsp = {},
          },
        },
        -- Right side
        lualine_x = {
          {
            lazy_status.updates,
            cond = lazy_status.has_updates,
            color = { fg = b.orange },
          },
          { "encoding" },
          { "fileformat" },
          { "filetype" },
        },
        lualine_y = { "progress" },
        lualine_z = { "location" },
      },
      inactive_sections = {
        lualine_a = {},
        lualine_b = { "branch" },
        lualine_c = {
          {
            "filename",
            path = 1, -- 0: Just the filename
            color = { fg = a.surface },
          },
        },
        lualine_x = {
          {
            "location",
            color = { fg = a.surface },
          },
        },
        lualine_y = {},
        lualine_z = {},
      },
      tabline = {},
      inactive_winbar = {},
      extensions = {},
    })
  end,
}
