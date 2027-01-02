return {
	'uga-rosa/ccc.nvim',
	event = "VeryLazy",
	cmd = { "CccPick", "CccConvert" },
	config = function()
		local ccc = require("ccc")
		local mapping = ccc.mapping

		ccc.setup({
			pickers = {
				-- Default colors came from Campbell (WindowsTerminal)
				ccc.picker.ansi_escape()
			},
			highlighter = {
				auto_enable = false, -- nvim-colorizer.lua paints colors; keep ccc for picking
				lsp = true,
			},
			alpha_show = "auto",
			highlight_mode = "bg",
			recognize = {
				input = true,
				output = true,
			},
			inputs = {
				ccc.input.rgb,
				ccc.input.hsl,
				ccc.input.cmyk,
			}
		})
	end,
}
