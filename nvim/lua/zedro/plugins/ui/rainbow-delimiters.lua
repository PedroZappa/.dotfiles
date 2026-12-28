return {
	'HiPhish/rainbow-delimiters.nvim',
	lazy = true,
	event = { "BufReadPre", "BufNewFile" },
	config = function()
		-- This module contains a number of default definitions
		local rainbow_delimiters = require 'rainbow-delimiters'

		---@type rainbow_delimiters.config
		vim.g.rainbow_delimiters = {
			-- The bundled vim query uses old parser node names ("dictionnary"),
			-- which fail against the installed tree-sitter-vim parser. It is also
			-- loaded for `vim` injections inside Lua (vim.cmd [[...]]), so disable
			-- that query name rather than only blacklisting the vim filetype.
			blacklist = { 'vim' },
			strategy = {
				[''] = rainbow_delimiters.strategy['global'],
			},
			query = {
				[''] = 'rainbow-delimiters',
				lua = 'rainbow-blocks',
				vim = 'disabled',
			},
			priority = {
				[''] = 110,
				lua = 210,
			},
			highlight = {
				-- 'RainbowDelimiterRed',
				-- 'RainbowDelimiterYellow',
				'RainbowDelimiterBlue',
				-- 'RainbowDelimiterOrange',
				'RainbowDelimiterCyan',
				-- 'RainbowDelimiterGreen',
				'RainbowDelimiterViolet',
			},
		}

	end,
}
