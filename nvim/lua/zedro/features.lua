--- Central switches for optional plugin groups and overlapping roles.
--- Flip a flag to true/false to enable or disable that plugin without uninstalling it.
return {
  ai = true,                     -- Copilot, Ollama
  colorizers = true,             -- color highlighter / picker group
  markdown = true,               -- Markdown preview and TOC
  nerdcommenter = false,         -- Comment.nvim is the active comment plugin
  nvim_colorizer = true,         -- nvim-colorizer.lua is the active highlighter
  nvim_highlight_colors = false, -- disabled in favor of nvim-colorizer.lua
  fidget = true,                 -- active notification + LSP progress UI; rest.nvim requires fidget.progress
}
