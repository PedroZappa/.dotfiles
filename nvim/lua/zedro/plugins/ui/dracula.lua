local palette = require("zedro.palette")
local b, a = palette.base, palette.accent

return {
  "Mofiqul/dracula.nvim",
  priority = 1000, -- Make sure it loads before all other plugins
  config = function()
    local dracula = require("dracula")
    dracula.setup({
      styles = {
        sidebars = "transparent", -- style for sidebars, see below
      },
      -- customize dracula color palette (from colors/zedro-dracula.toml)
      colors = {
        bg = b.bg,
        fg = b.fg,
        selection = b.selection,
        comment = b.comment,
        red = b.red,
        orange = b.orange,
        yellow = b.yellow,
        green = b.green,
        purple = b.purple,
        cyan = b.cyan,
        pink = b.pink,
        bright_red = b.bright_red,
        bright_green = b.bright_green,
        bright_yellow = b.bright_yellow,
        bright_blue = b.bright_blue,
        bright_magenta = b.bright_magenta,
        bright_cyan = b.bright_cyan,
        bright_white = b.bright_white,
        menu = b.menu,
        visual = b.visual,
        gutter_fg = b.gutter_fg,
        nontext = b.nontext,
        white = b.white,
        black = b.black,
      },
      -- show the '~' characters after the end of buffers
      show_end_of_buffer = true,    -- default false
      -- use transparent background
      transparent_bg = true,        -- default false
      -- set custom lualine background color
      lualine_bg_color = a.surface, -- default nil
      -- set italic comment
      italic_comment = true,        -- default false
      -- overrides the default highlights with table see `:h synIDattr`
      overrides = {
        Normal = { bg = "NONE" },
        FloatBorder = { fg = a.yellow, bg = a.surface },
        NonText = { bg = a.surface },
        Search = { bg = a.green_search },
        CurSearch = { bg = a.green_search, fg = a.purple },
        WhichKey = { fg = a.green },
        WhichKeyFloat = { bg = a.surface_alt },
        WhichKeySeparator = { fg = a.purple },
        TelescopeNormal = { bg = a.surface },
        TelescopeSelection = { bg = a.selection, fg = a.surface },
        TelescopePreviewBorder = { fg = a.green },
        TelescopeResultsBorder = { fg = a.green },
        TelescopePromptBorder = { fg = a.green },
        TelescopeBorder = { fg = a.yellow_alt },
        TermCursor = { fg = a.green },
        NormalFloat = { bg = a.surface },
        WinSeparator = { fg = a.purple, bg = a.surface },
        NotifyBackground = { bg = a.surface },
        NoiceCmdlinePopupBorder = { fg = a.green },
        NoiceCmdlineIcon = { fg = a.yellow_alt },
        BufferLineFill = { bg = a.surface },
        StatusLine = { bg = a.surface },
        NvimTreeWinSeparator = { fg = a.purple, bg = a.surface },
        NvimTreeFolderArrowClosed = { fg = a.green },
        NvimTreeFolderArrowOpen = { fg = a.green },
        NvimTreeIndentMarker = { fg = a.yellow },
        NvimTreeNormal = { bg = "NONE", ctermbg = "NONE" },
        NvimTreeRootFolder = { bg = "NONE", ctermbg = "NONE", fg = b.bright_green },
        CursorLineNr = { fg = a.yellow },
        NvimTreeLineNr = { fg = a.green },
        LineNr = { fg = b.bright_blue },
        LspFloatWinBorder = { fg = a.yellow },
        LspFloatBorder = { fg = a.yellow },
        LspInfoBorder = { fg = a.yellow },
        TreesitterContextBottom = { underline = true, sp = "Grey" },
        TreesitterContextLineNumberBottom = { underline = true, sp = "Grey" },
        NeoTreeBufferNumber = { fg = a.yellow },
        NeoTreeCursorLine = { fg = a.green, bg = a.surface, underline = true },
        NeoTreeTabActive = { fg = a.yellow, bold = true },
        NeoTreeTabSeparatorActive = { bg = a.purple_soft, fg = a.surface },
        NeoTreeRootName = { fg = a.green, bold = true, italic = true },
        NeoTreeIndentMarker = { fg = a.yellow },
        NeoTreeSignColumn = { fg = a.yellow },
        NeoTreeFileIcon = { fg = "green", bold = true },
        NeoTreeDotfile = { fg = b.comment },
        NeoTreeGitUnstaged = { fg = a.purple_soft },
        NeoTreeGitModified = { fg = a.purple_soft },
        NeoCodeiumLabel = { bg = a.green, fg = a.surface },
        BlinkCmpMenu = { bg = a.surface },
        BlinkCmpScrollBarThumb = { fg = a.purple_soft },
        BlinkCmpScrollBarGutter = { bg = a.surface },
        BlinkCmpDocBorder = { fg = a.yellow },
        BlinkCmpMenuBorder = { fg = a.yellow },
        BlinkCmpMenuSelection = { fg = a.green, bg = a.selection, bold = true },
        BlinkCmpGhostText = { fg = a.purple_soft, undercurl = true },
        -- Comment captures use Dracula palette colors so each comment kind is
        -- distinguishable without leaving the scheme: gray = prose, cyan =
        -- documentation, green = note, orange = warning, red = error.
        ["@comment"] = { fg = b.comment, italic = true },
        ["@comment.documentation"] = { fg = b.cyan, italic = true },
        ["@string.documentation"] = { fg = b.cyan, italic = true }, -- Python docstrings
        ["@comment.todo"] = { fg = b.cyan, bold = true },           -- TODO, WIP
        ["@comment.note"] = { fg = b.green, italic = true },         -- NOTE, INFO, PERF, TEST
        ["@comment.warning"] = { fg = b.orange, bold = true },        -- HACK, WARN, FIX
        ["@comment.error"] = { fg = b.red, bold = true },          -- FIXME, BUG, ERROR
        -- Doc annotation tags (LuaDoc, JSDoc, Doxygen) via after/queries.
        ["@comment.tag"] = { fg = b.purple, bold = true },
        ["@comment.tag.return"] = { fg = b.green, bold = true },
        ["@comment.tag.parameter"] = { fg = b.yellow, bold = true },
        ["@comment.tag.modifier"] = { fg = b.pink, bold = true }, -- @private, @public
        ["@tag"] = { fg = b.pink, bold = true },
        AvanteSidebarWinSeparator = { fg = a.purple, bg = a.surface },
        NotifyINFOBorder = { fg = a.yellow },
        LspSagaBorderTitle = { fg = a.yellow },
        lualine_a_insert = { bg = a.green },
        lualine_a_normal = { bg = a.purple },
        -- lualine_a_visual = { bg = a.surface },
      },

      -- You can use overrides as table like this
      -- overrides = {
      --   NonText = { fg = "white" }, -- set NonText fg to white
      --   NvimTreeIndentMarker = { link = "NonText" }, -- link to NonText highlight
      --   Nothing = {} -- clear highlight of Nothing
      -- },
      -- Or you can also use it like a function to get color from theme
      -- overrides = function (colors)
      --   return {
      --     NonText = { fg = colors.white }, -- set NonText fg to white of theme
      --   }
      -- end,
    })
    -- Load colorscheme
    vim.cmd("colorscheme dracula")
    vim.api.nvim_set_hl(0, "@constructor", { bold = true })
    vim.api.nvim_set_hl(0, "@constant", { bold = true })
    vim.api.nvim_set_hl(0, "@lsp.type.property", { italic = true })

  end,
}
