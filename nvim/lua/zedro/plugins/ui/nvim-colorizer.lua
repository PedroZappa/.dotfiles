local features = require("zedro.features")

return {
	"catgoose/nvim-colorizer.lua",
	enabled = features.colorizers and features.nvim_colorizer,
	config = function ()
		require("colorizer").setup()
	end
}
