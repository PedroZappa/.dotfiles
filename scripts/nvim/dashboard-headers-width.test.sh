#!/usr/bin/env bash
# Regression check: dashboard ASCII headers must fit the dashboard column width.
# An over-wide header forces the left pane to expand and breaks two-column rendering.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT"

grep -q '^      width = 50,' nvim/lua/zedro/plugins/ui/snacks.lua \
  || { printf 'FAIL dashboard width is not 50 (update this check)\n' >&2; exit 1; }

nvim --headless -u NONE -c 'lua
package.path = "nvim/lua/?.lua;" .. package.path
local headers = require("zedro.headers")
assert(#headers > 0, "no dashboard headers found")
local bad = {}
for i, art in ipairs(headers) do
  local width = 0
  for line in art:gmatch("[^\n]+") do
    width = math.max(width, vim.fn.strdisplaywidth(line))
  end
  if width > 50 then
    bad[#bad + 1] = string.format("#%d (%d cols)", i, width)
  end
end
if #bad > 0 then
  print("FAIL headers wider than 50 columns: " .. table.concat(bad, ", "))
  vim.cmd("cq 1")
else
  print(string.format("PASS all %d dashboard headers fit within 50 columns", #headers))
end
' -c 'qa!' 2>&1 | grep -E '^(PASS|FAIL)'
