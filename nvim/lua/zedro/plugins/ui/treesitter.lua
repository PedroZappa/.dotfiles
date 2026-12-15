return {
  "nvim-treesitter/nvim-treesitter",
  branch = "main",
  -- `main` branch is a full rewrite (Nvim 0.12+); it does not support lazy-loading
  lazy = false,
  dependencies = {
    "OXY2DEV/markview.nvim",
    -- "nvim-treesitter/nvim-treesitter-textobjects",
    -- "nvim-treesitter/nvim-treesitter-context",
    -- "nvim-treesitter/nvim-treesitter-refactor", -- Provides "got to def" capabilities
    -- { "nushell/tree-sitter-nu", build = ":TSUpdate nu" },
  },
  build = ":TSUpdate",
  config = function()
    vim.filetype.add({
      extension = {
        strdl = "strudel",
        strudel = "strudel",
      },
    })
    vim.treesitter.language.register("strudel", { "strudel", "strdl" })

    -- Legacy `ensure_installed` equivalents (the old `configs.setup` API is gone)
    require("nvim-treesitter").install({
      "nix",
      "c",
      -- Provides @comment.todo/note/warning/error captures inside comments.
      "comment",
      "cpp",
      "doxygen",
      "jsdoc",
      "luadoc",
      "bash",
      "lua",
      "vim",
      "vimdoc",
      "query",
      "python",
      "javascript",
      "typescript",
      "html",
      "markdown",
      "make",
      "http",
    })

    -- `main` branch does not enable highlighting on its own; start it for every
    -- buffer that has a parser. Doc comments (Doxygen/JSDoc/LuaDoc) are then
    -- picked up by the built-in queries and injections.
    vim.api.nvim_create_autocmd("FileType", {
      callback = function(event)
        if vim.treesitter.highlighter.active[event.buf] then
          return
        end
        local lang = vim.treesitter.language.get_lang(vim.bo[event.buf].filetype)
        if not lang then
          return
        end
        pcall(vim.treesitter.start, event.buf, lang)
      end,
    })

    -- https://github.com/nvim-treesitter/nvim-treesitter-context
    -- require("treesitter-context").setup({
    --   enable = true,            -- Enable this plugin (Can be enabled/disabled later via commands)
    --   max_lines = 0,            -- How many lines the window should span. Values <= 0 mean no limit.
    --   min_window_height = 0,    -- Minimum number of lines the window should span
    --   line_numbers = true,
    --   multiline_threshold = 20, -- Maximum number of lines to show for a single context
    --   trim_scope = "outer",     -- Which context lines to discard if `max_lines` is exceeded. Choices: 'inner', 'outer'
    --   mode = "cursor",          -- Line used to calculate context. Choices: 'cursor', 'topline'
    --   -- Separator between context and content. Should be a single character string, like '-', or nil
    --   separator = nil,
    --   zindex = 20,     -- The Z-index of the context window
    --   on_attach = nil, -- (fun(buf: integer): boolean) return false to disable attaching
    -- })
    -- Jump to context
    vim.keymap.set("n", "[c", function()
      require("treesitter-context").go_to_context(vim.v.count1)
    end, { silent = true })
  end,
}
