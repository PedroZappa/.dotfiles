local features = require("zedro.features")

return {
  "hedyhli/markdown-toc.nvim",
  enabled = features.markdown,
  ft = "markdown",  -- Lazy load on markdown filetype
  cmd = { "Mtoc" }, -- Or, lazy load on "Mtoc" command
  opts = {
    -- Your configuration here (optional)
  },
}
