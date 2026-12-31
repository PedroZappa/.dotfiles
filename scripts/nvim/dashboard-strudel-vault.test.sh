#!/usr/bin/env bash
# Regression checks for the consolidated Snacks dashboard "Strudel Vault" item.
# Loads the real plugin spec in headless Neovim with stubbed picker and select.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SPEC="$ROOT/nvim/lua/zedro/plugins/ui/snacks.lua"
FIXTURE="$(mktemp -d "${TMPDIR:-/tmp}/opencode/strudel-vault.XXXXXX")"
trap 'rm -rf "$FIXTURE"' EXIT
mkdir -p "$FIXTURE/vault" "$FIXTURE/start"

NVIM_SCRIPT="$FIXTURE/check.lua"
cat > "$NVIM_SCRIPT" <<'LUA'
local lua_root = os.getenv("ROOT") .. "/nvim/lua"
vim.opt.rtp:prepend(lua_root)
package.path = lua_root .. "/?.lua;" .. lua_root .. "/?/init.lua;" .. package.path
local spec = dofile(os.getenv("SPEC"))
local keys = spec.opts.dashboard.preset.keys
local item
for _, k in ipairs(keys) do
  if k.desc == "Strudel Vault" then item = k end
  assert(k.desc ~= "New Strudel Buffer", "separate New Strudel Buffer item remains")
  assert(k.desc ~= "Open Strudel Vault", "separate Open Strudel Vault item remains")
end
assert(item, "dashboard item missing")
assert(item.key == "S", "unexpected key: " .. tostring(item.key))

local picked = {}
local notified = {}
local choices = nil
local prompt = nil
_G.Snacks = {
  dashboard = {
    pick = function(cmd, opts)
      picked[#picked + 1] = { cmd = cmd, cwd = opts and opts.cwd }
    end,
  },
}
local notify = vim.notify
vim.notify = function(msg, level)
  notified[#notified + 1] = { msg = msg, level = level }
end
vim.ui.select = function(items, opts, on_choice)
  choices = items
  prompt = opts and opts.prompt
  on_choice(items[tonumber(os.getenv("PICK"))], tonumber(os.getenv("PICK")))
end

local fixture = os.getenv("FIXTURE")
local start = fixture .. "/start"
local vault = fixture .. "/vault"
local strdl_new_calls = 0
vim.api.nvim_create_user_command("StrdlNew", function()
  strdl_new_calls = strdl_new_calls + 1
  vim.cmd("lcd " .. vim.fn.fnameescape(vault))
  vim.cmd("ene | setfiletype strudel")
end, {})

-- The single item offers both actions and delegates New Strudel Buffer.
vim.env.STRUDEL_VAULT_PATH = vault
vim.fn.chdir(start)
vim.env.PICK = "1"
item.action()
assert(
  prompt == "Strudel Vault" and choices[1] == "New Strudel Buffer"
    and choices[2] == "Open Strudel Vault",
  "unexpected choice list: " .. vim.inspect({ prompt = prompt, choices = choices })
)
assert(strdl_new_calls == 1, "StrdlNew not called")
assert(vim.fn.getcwd() == vault, "buffer cwd did not change to vault")
assert(#notified == 0 and #picked == 0, "unexpected notification or picker")
print("PASS New Strudel Buffer choice delegates to :StrdlNew")

-- Fallback without :StrdlNew still opens a strudel buffer in the vault.
vim.api.nvim_del_user_command("StrdlNew")
vim.fn.chdir(start)
item.action()
assert(vim.fn.getcwd() == vault, "fallback cwd did not change to vault")
assert(vim.bo.filetype == "strudel", "fallback filetype not strudel")
assert(#notified == 0, "unexpected notification")
print("PASS fallback opens a Strudel buffer with vault cwd")

-- From an unrelated cwd, Open Strudel Vault chdirs and picks there.
vim.fn.chdir(start)
vim.env.PICK = "2"
item.action()
assert(vim.fn.getcwd() == vault, "cwd did not change to vault")
assert(
  #picked == 1 and picked[1].cmd == "files" and picked[1].cwd == vault,
  "picker not called with vault cwd"
)
assert(#notified == 0, "unexpected notification")
print("PASS Open Strudel Vault choice chdirs and picks in the vault")

-- Missing directory: notify an error, do not chdir or open a picker.
vim.fn.chdir(start)
vim.env.STRUDEL_VAULT_PATH = fixture .. "/missing"
item.action()
assert(vim.fn.getcwd() == start, "cwd changed on missing vault")
assert(#picked == 1, "picker called on missing vault")
assert(
  #notified == 1 and notified[1].level == vim.log.levels.ERROR,
  "missing vault not reported"
)
print("PASS missing vault reports an error without changing cwd")

-- Default path is home-relative, so Linux and macOS share the same subfolder.
vim.env.STRUDEL_VAULT_PATH = nil
local expected = vim.fn.expand("~/C0D3/STRUDEL/strudel.vault")
assert(
  expected:find("/C0D3/STRUDEL/strudel.vault$"),
  "default path is not home-relative"
)
print("PASS default path is home-relative")
LUA

ROOT="$ROOT" SPEC="$SPEC" FIXTURE="$FIXTURE" NVIM_SCRIPT="$NVIM_SCRIPT" \
  nvim --headless --clean -c 'lua dofile(os.getenv("NVIM_SCRIPT"))' -c 'qa!'
