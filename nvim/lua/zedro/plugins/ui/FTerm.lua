return {
	"numToStr/FTerm.nvim",
	config = function()
		local fterm = require'FTerm'
		local dimensions = {
			height = 0.7,
			width = 0.7,
			x = 0.5,
			y = 0.5,
		}

		-- floating terminal
		fterm.setup({
			border = 'double',
			dimensions= dimensions,
			hl = 'Normal',
		})

		-- floating xtop
		fterm:new({
			ftype = 'fterm_htop',
			cmd = 'htop',
			dimensions= dimensions,
			border = 'rounded',
		})
	end,
}
