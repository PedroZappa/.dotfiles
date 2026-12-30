#!/usr/bin/env bash
# Regression checks for the Snacks dashboard "Open Strudel Vault" item.
# Loads the real plugin spec in headless Neovim with a stubbed picker so no
# user directories or pickers are touched.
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
  if k.desc == "Open Strudel Vault" then item = k end
end
assert(item, "dashboard item missing")
assert(item.key == "v", "unexpected key: " .. tostring(item.key))

local picked = {}
local notified = {}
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

local fixture = os.getenv("FIXTURE")
local start = fixture .. "/start"
local vault = fixture .. "/vault"

-- From an unrelated cwd, the item chdirs into the vault and picks there.
vim.env.STRUDEL_VAULT_PATH = vault
vim.fn.chdir(start)
item.action()
assert(vim.fn.getcwd() == vault, "cwd did not change to vault")
assert(
  #picked == 1 and picked[1].cmd == "files" and picked[1].cwd == vault,
  "picker not called with vault cwd"
)
assert(#notified == 0, "unexpected notification")
print("PASS item chdirs and picks in the vault")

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
