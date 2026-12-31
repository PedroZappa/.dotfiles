#!/usr/bin/env bash
# Regression check that all user keymaps are defined in nvim/lua/zedro/core/mappings.lua.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FIXTURE="$(mktemp -d "${TMPDIR:-/tmp}/opencode/keymaps.XXXXXX")"
trap 'rm -rf "$FIXTURE"' EXIT

NVIM_SCRIPT="$FIXTURE/check.lua"
cat > "$NVIM_SCRIPT" <<'LUA'
local root = os.getenv("ROOT") .. "/nvim"
local mappings_file = root .. "/lua/zedro/core/mappings.lua"

local function walk(dir, out)
  local handle = assert(vim.uv.fs_scandir(dir))
  while true do
    local name, kind = vim.uv.fs_scandir_next(handle)
    if not name then break end
    local path = dir .. "/" .. name
    if kind == "directory" then
      walk(path, out)
    elseif name:match("%.lua$") then
      out[#out + 1] = path
    end
  end
end

local files = {}
walk(root, files)
assert(#files > 0, "no Lua files found")

local forbidden = {
  "vim%.keymap%.set%s*%(",
  "vim%.keymap%.del%s*%(",
  "vim%.api%.nvim_set_keymap%s*%(",
  "vim%.api%.nvim_buf_set_keymap%s*%(",
}

for _, path in ipairs(files) do
  if path ~= mappings_file then
    for line in io.lines(path) do
      local code = line:gsub("%s*%-%-.*$", "")
      for _, pattern in ipairs(forbidden) do
        assert(
          not code:match(pattern),
          "keymap defined outside " .. mappings_file .. ": " .. path .. " -> " .. line
        )
      end
    end
  end
end
print("PASS no vim.keymap calls outside core/mappings.lua")

-- Loading each plugin spec must not declare top-level lazy `keys` (those define keymaps too).
local lua_root = root .. "/lua"
vim.opt.rtp:prepend(lua_root)
package.path = lua_root .. "/?.lua;" .. lua_root .. "/?/init.lua;" .. package.path
for _, path in ipairs(files) do
  if path:find("/lua/zedro/plugins/", 1, true) then
    local spec = assert(loadfile(path))()
    local specs = type(spec) == "table" and spec[1] and spec or { spec }
    for _, entry in ipairs(specs) do
      if type(entry) == "table" then
        assert(entry.keys == nil, "lazy keys declared in " .. path)
      end
    end
  end
end
print("PASS no lazy keys in plugin specs")

-- Load mappings.lua in isolation with a stub snacks module.
local toggle = setmetatable({}, {
  __index = function(_, _)
    return function()
      return { map = function() end }
    end
  end,
})
package.loaded["snacks"] = {
  picker = setmetatable({}, { __index = function() return function() end end }),
  toggle = toggle,
}
local mappings = require("zedro.core.mappings")
assert(type(mappings.toggle_dap_keys) == "function", "toggle_dap_keys not exported")

local function mapped(lhs, mode)
  return vim.fn.maparg(lhs, mode or "n") ~= ""
end

assert(mapped("<leader>e"), "Snacks explorer mapping missing")
assert(mapped("<leader>sm"), "Maximizer mapping missing")
assert(mapped("<leader>tds"), "NeoTree document symbols mapping missing")
assert(mapped("<leader>nc"), "NeoColumn mapping missing")
assert(mapped("s"), "Flash mapping missing")
assert(mapped("<leader>ff"), "Snacks picker mapping missing")
assert(mapped("<leader>ll"), "Lint mapping missing")
assert(mapped("<leader>nrm"), "Norminette mapping missing")

assert(not mapped("<leader>dgb"), "DAP session keys should start disabled")
mappings.toggle_dap_keys()
assert(mapped("<leader>dgb"), "DAP session keys not enabled")
assert(mapped("v"), "DAP hover not enabled")
mappings.toggle_dap_keys()
assert(not mapped("<leader>dgb"), "DAP session keys not disabled")
assert(not mapped("v"), "DAP hover not disabled")
print("PASS centralized mappings load and DAP session toggle works")
LUA

ROOT="$ROOT" NVIM_SCRIPT="$NVIM_SCRIPT" \
  nvim --headless --clean -c 'lua dofile(os.getenv("NVIM_SCRIPT"))' -c 'qa!'
