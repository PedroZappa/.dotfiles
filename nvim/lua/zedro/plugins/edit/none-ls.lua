return {
  "nvimtools/none-ls.nvim",
  dependencies = { "nvim-lua/plenary.nvim" },
  config = function()
    local null_ls = require("null-ls")
    local gitsigns = null_ls.builtins.code_actions.gitsigns.with({
      config = {
        filter_actions = function(title)
          return title:lower():match("blame") == nil -- filter out blame actions
        end,
      },
    })

    -- Only register sources whose binary is installed, so opening a buffer
    -- doesn't repeatedly spawn (and fail on) missing linters/formatters.
    -- Scan deduplicated PATH dirs once: calling vim.fn.executable() per source
    -- on a long PATH costs ~1s at startup on macOS.
    local exes = {}
    local seen_dirs = {}
    for _, dir in ipairs(vim.split(vim.env.PATH or "", ":")) do
      if dir ~= "" and not seen_dirs[dir] then
        seen_dirs[dir] = true
        local handle = vim.uv.fs_scandir(dir)
        if handle then
          while true do
            local name, kind = vim.uv.fs_scandir_next(handle)
            if not name then
              break
            end
            if kind == "file" or kind == "link" then
              local stat = vim.uv.fs_stat(dir .. "/" .. name)
              if stat and bit.band(stat.mode, 73) ~= 0 then -- any execute bit
                exes[name] = true
              end
            end
          end
        end
      end
    end

    local function available(builtin)
      local cmd = builtin._opts and builtin._opts.command
      if type(cmd) == "table" then
        cmd = cmd[1]
      end
      if type(cmd) ~= "string" then
        return true -- built-in Lua source with no external binary
      end
      return exes[vim.fn.fnamemodify(cmd, ":t")] == true
    end

    local sources = {
      gitsigns,
      null_ls.builtins.code_actions.refactoring,
      null_ls.builtins.completion.spell,
      null_ls.builtins.hover.dictionary,
      null_ls.builtins.hover.printenv,
    }

    local optional = {
      -- Diagnostics
      null_ls.builtins.diagnostics.write_good,      -- markdown
      null_ls.builtins.diagnostics.markdownlint,    -- markdown
      null_ls.builtins.diagnostics.vint,            -- Vimscript
      null_ls.builtins.diagnostics.zsh,             -- zsh
      null_ls.builtins.diagnostics.yamllint,        -- YAML
      null_ls.builtins.diagnostics.stylelint,       -- css, less, sass
      null_ls.builtins.diagnostics.cmake_lint,      -- CMake
      null_ls.builtins.diagnostics.cppcheck,        -- C/C++
      null_ls.builtins.diagnostics.gccdiag,         -- C/C++
      null_ls.builtins.diagnostics.statix,          -- Nix
      null_ls.builtins.diagnostics.deadnix,         -- Nix
      null_ls.builtins.diagnostics.sqruff,          -- SQL
      null_ls.builtins.diagnostics.vacuum,          -- OpenAPI linter
      -- Formatting
      null_ls.builtins.formatting.codespell,        -- Spell checker
      null_ls.builtins.formatting.stylua,           -- lua
      null_ls.builtins.formatting.alejandra,        -- Nix formatter
      null_ls.builtins.formatting.clang_format,     -- C/C++
      null_ls.builtins.formatting.cmake_format,     -- CMake
      null_ls.builtins.formatting.gersemi,          -- CMake
      null_ls.builtins.formatting.biome,            -- javascript, typescript, json, etc.
      null_ls.builtins.formatting.djlint,           -- django, jinja.html
      null_ls.builtins.formatting.isort,            -- python
      null_ls.builtins.formatting.nginx_beautifier, -- NGINX
      null_ls.builtins.formatting.ocdc,             -- Changelog formatter
    }
    for _, builtin in ipairs(optional) do
      if available(builtin) then
        sources[#sources + 1] = builtin
      end
    end

    null_ls.setup({
      sources = sources,
      border = nil,
      cmd = { "nvim" },
      debounce = 250,
      debug = false,
      default_timeout = 5000,
      diagnostic_config = {},
      diagnostics_format = "#{m}",
      fallback_severity = vim.diagnostic.severity.ERROR,
      log_level = "warn",
      notify_format = "[null-ls] %s",
      on_attach = nil,
      on_init = nil,
      on_exit = nil,
      root_dir = require("null-ls.utils").root_pattern(".null-ls-root", "Makefile", ".git"),
      root_dir_async = nil,
      should_attach = nil,
      temp_dir = "~/.null-ls",
      update_in_insert = false,
    })
  end,
}
