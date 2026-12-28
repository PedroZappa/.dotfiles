return {
  'ecthelionvi/NeoColumn.nvim',
  event = "BufReadPre",
  keys = {
    { "<leader>nc", "<cmd>ToggleNeoColumn<cr>", noremap = true, silent = true, desc = "Toggle NeoColumn" },
  },
  opts = {
    fg_color = "",
    bg_color = "",
    NeoColumn = "80",
    always_on = true,
    custom_NeoColumn = {
      markdown = "88",
    },
    -- excluded_ft = { "text", "markdown" },
  },
}
