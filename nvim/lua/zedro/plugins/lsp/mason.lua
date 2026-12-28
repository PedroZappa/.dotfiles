return {
  "williamboman/mason.nvim",
  dependencies = {
    "williamboman/mason-lspconfig.nvim",
    "WhoIsSethDaniel/mason-tool-installer.nvim",
  },
  event = { "BufReadPre", "BufNewFile" },
  cmd = { "Mason", "MasonInstall", "MasonToolsInstall" },
  config = function()
    local lsp_zero = require("lsp-zero")
    local lspconfig = require("lspconfig")
    local mason = require("mason")
    local mason_lspconfig = require("mason-lspconfig")
    local mason_tool_installer = require("mason-tool-installer")
    local util = require("lspconfig/util")
    local path = util.path

    -- Prefer a binary on PATH (Mason or Homebrew); fall back to NixOS store
    -- paths only when they exist, so servers work on both macOS and NixOS.
    local nix_system = "/run/current-system/sw"
    local function exe(name, nix_name)
      local found = vim.fn.exepath(name)
      if found ~= "" then
        return found
      end
      local nix_path = nix_system .. "/bin/" .. (nix_name or name)
      if vim.fn.executable(nix_path) == 1 then
        return nix_path
      end
      return name
    end

    local function file_exists(name)
      local f = io.open(name, "r")
      if f ~= nil then
        io.close(f)
        return true
      end
      return false
    end

    local function get_python_path(workspace)
      if vim.env.VIRTUAL_ENV then
        return path.join(vim.env.VIRTUAL_ENV, "bin", "python")
      end
      for _, pattern in ipairs({ "*", ".*" }) do
        local match = vim.fn.glob(path.join(workspace, pattern, "pyvenv.cfg"))
        if match ~= "" then
          return path.join(path.dirname(match), "bin", "python")
        end
      end
      local default_venv_path = path.join(vim.env.HOME, "virtualenvs", "nvim-venv", "bin", "python")
      if file_exists(default_venv_path) then
        return default_venv_path
      end
      local py = vim.fn.exepath("python3")
      if py ~= "" then
        return py
      end
      py = vim.fn.exepath("python")
      return py ~= "" and py or "python"
    end

    -- lsp-zero's default capabilities are configured in plugins/lsp/lspconfig.lua;
    -- avoid eagerly loading blink.cmp here (that adds ~45ms to startup).
    local function lsp_capabilities()
      return lsp_zero.get_capabilities()
    end

    mason.setup({
      ui = {
        icons = {
          package_installed = "✔️",
          package_pending = "➿",
          package_uninstalled = "💤",
        },
      },
    })

    -- Manual installs only: run :MasonToolsInstall / :MasonInstall when needed,
    -- so opening a file never triggers installs or registry network checks.
    mason_tool_installer.setup({
      ensure_installed = {
        "prettier", -- prettier formatter
        "stylua",   -- lua formatter
        "black",    -- python formatter
        "debugpy",  -- python debugger
      },
      run_on_start = false,
    })

    -- Previously auto-installed servers for reference:
    -- clangd, lua_ls, jsonls, html, ts_ls, css_variables, tailwindcss, pyright, hyprls
    mason_lspconfig.setup({
      automatic_installation = false,
      handlers = {
        -- Default handler for servers without a custom override below.
        function(server_name)
          lsp_zero.default_setup(server_name)
        end,
        lua_ls = function()
          lspconfig.lua_ls.setup({
            cmd = { exe("lua-language-server") },
            capabilities = lsp_capabilities(),
            settings = {
              Lua = {
                formatting = {
                  command = { exe("stylua") },
                },
                format = {
                  enable = true,
                  defaultConfig = {
                    tab_width = 2,
                    indent_style = "space",
                    indent_width = 2,
                    continuation_indent = 2,
                  },
                },
                diagnostics = {
                  globals = { "vim" },
                },
                workspace = {
                  library = {
                    [vim.fn.expand("$VIMRUNTIME/lua")] = true,
                    [vim.fn.expand("$VIMRUNTIME/lua/vim/lsp")] = true,
                  },
                  maxPreload = 1000,
                  preloadFileSize = 100,
                },
              },
            },
          })
        end,
        clangd = function()
          local cwd = vim.uv.cwd()
          local cmd = {
            exe("clangd"),
            "--compile-commands-dir=" .. cwd,
            "--background-index",
            "--clang-tidy",
            "--header-insertion=iwyu",
            "--completion-style=detailed",
            "--function-arg-placeholders",
            "--fallback-style=llvm",
            "--suggest-missing-includes",
          }
          local fallback_flags = {
            "-I" .. cwd .. "/inc",
            "-I" .. cwd .. "/include",
            "-I/usr/local/include",
          }
          if vim.fn.isdirectory(nix_system .. "/lib") == 1 then
            table.insert(cmd, "--query-driver=/nix/store/*/bin/*")
            table.insert(fallback_flags, "-I" .. nix_system .. "/lib")
            table.insert(fallback_flags, "-I" .. nix_system .. "/bin")
          end
          lspconfig.clangd.setup({
            cmd = cmd,
            capabilities = lsp_capabilities(),
            init_options = {
              clangdFileStatus = true,
              additionalIncludes = { cwd .. "/include" },
              fallbackFlags = fallback_flags,
            },
            filetypes = { "c", "h", "hpp", "cpp", "objc", "objcpp" },
          })
        end,
        pyright = function()
          lspconfig.pyright.setup({
            cmd = { exe("pyright") },
            capabilities = lsp_capabilities(),
            filetypes = { "python" },
            single_file_support = false,
            settings = {
              python = {
                analysis = {
                  autoSearchPaths = true,
                  diagnosticMode = "openFilesOnly",
                  useLibraryCodeForTypes = true,
                },
              },
            },
            before_init = function(_, config)
              config.settings.python.pythonPath = get_python_path(config.root_dir)
            end,
          })
        end,
        ruff = function()
          lspconfig.ruff.setup({
            cmd = { exe("ruff"), "server" },
            capabilities = lsp_capabilities(),
          })
        end,
        bashls = function()
          lspconfig.bashls.setup({
            cmd = { exe("bash-language-server"), "start" },
            capabilities = lsp_capabilities(),
            filetypes = { "bash", "sh" },
            root_dir = function(fname)
              return vim.fs.dirname(vim.fs.find(".git", { path = fname, upward = true })[1])
            end,
            settings = {
              bashIde = {
                globPattern = vim.env.GLOB_PATTERN or "*@(.sh|.inc|.bash|.command)",
              },
            },
          })
        end,
        nil_ls = function()
          lspconfig.nil_ls.setup({
            cmd = { exe("nil") },
            capabilities = lsp_capabilities(),
            filetypes = { "nix" },
            root_dir = util.root_pattern("flake.nix", ".git"),
            settings = {
              ["nil"] = {
                formatting = {
                  command = { exe("alejandra") },
                },
              },
            },
          })
        end,
      },
    })
  end,
}
