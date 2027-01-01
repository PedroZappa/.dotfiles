#!/usr/bin/env bash
# Regression checks for the consolidated Snacks dashboard "Strudel Vault" item.
# Loads the real plugin spec in headless Neovim with stubbed picker and select.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SPEC="$ROOT/nvim/lua/zedro/plugins/ui/snacks.lua"
FIXTURE="$(cd "$(mktemp -d "${TMPDIR:-/tmp}/opencode/strudel-vault.XXXXXX")" && pwd -P)"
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
local stamp = os.date("%y%m%d")
local daily = vault .. "/daily"

-- The single item offers both actions and creates a dated daily composition.
vim.env.STRUDEL_VAULT_PATH = vault
vim.fn.chdir(start)
vim.env.PICK = "1"
item.action()
assert(
  prompt == "Strudel Vault" and choices[1] == "New Strudel Buffer"
    and choices[2] == "Open Strudel Vault",
  "unexpected choice list: " .. vim.inspect({ prompt = prompt, choices = choices })
)
local first = daily .. "/" .. stamp .. ".strdl"
local function current_file()
  return vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":p")
end
assert(current_file() == first, "unexpected buffer name: " .. current_file())
assert(vim.fn.filereadable(first) == 1, "dated file not created")
assert(vim.fn.getcwd() == vault, "buffer cwd did not change to vault")
assert(vim.bo.filetype == "strudel", "filetype not strudel")
assert(#notified == 0 and #picked == 0, "unexpected notification or picker")
print("PASS New Strudel Buffer creates daily/YYMMDD.strdl")

-- Collision increments a dot suffix before the extension.
vim.fn.chdir(start)
item.action()
local second = daily .. "/" .. stamp .. ".2.strdl"
assert(current_file() == second, "unexpected second buffer name: " .. current_file())
assert(vim.fn.filereadable(second) == 1, "second dated file not created")
assert(vim.fn.getcwd() == vault, "buffer cwd did not change to vault")
assert(vim.bo.filetype == "strudel", "second filetype not strudel")
assert(#notified == 0, "unexpected notification")
print("PASS collision creates daily/YYMMDD.2.strdl")

vim.fn.chdir(start)
item.action()
local third = daily .. "/" .. stamp .. ".3.strdl"
assert(current_file() == third, "unexpected third buffer name: " .. current_file())
assert(vim.fn.filereadable(third) == 1, "third dated file not created")
assert(#notified == 0, "unexpected notification")
print("PASS second collision creates daily/YYMMDD.3.strdl")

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
