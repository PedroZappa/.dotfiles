local features = require("zedro.features")

return {
	"catgoose/nvim-colorizer.lua",
	enabled = features.colorizers and features.nvim_colorizer,
	event = "BufReadPre",
	config = function()
		-- Neovim 0.12+ document_color paints its own backgrounds on named colors;
		-- colorizer is the single highlighter and must override competing marks.
		if vim.lsp.document_color then
			vim.lsp.document_color.enable(false)
		end
		require("colorizer").setup({
			options = {
				parsers = {
					css = true,
					names = { enable = false }, -- avoids shading "green"/"red" inside variable names
					custom = { require("zedro.color_var").parser },
				},
				display = {
					priority = {
						default = vim.hl.priorities.user,
						lsp = vim.hl.priorities.user + 50,
					},
				},
			},
		})
	end,
}
