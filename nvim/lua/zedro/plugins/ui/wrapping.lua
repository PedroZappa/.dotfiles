return {
  "andrewferrier/wrapping.nvim",
  cmd = { "ToggleWrapMode", "SoftWrapMode", "HardWrapMode" },
  opts = {
    notify_on_switch = true,
    auto_set_mode_filetype_allowlist = {
      "asciidoc",
      "gitcommit",
      "latex",
      "mail",
      "markdown",
      "rst",
      "tex",
      "text",
    },
  },
}
