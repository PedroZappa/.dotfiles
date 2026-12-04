-- Development override for the Strudel parser.
--
-- strdl.nvim registers `parser/strudel.so` from 'runtimepath' before falling
-- back to its bootstrapped copy in stdpath('data'). Prepending a runtime
-- directory that links to the local tree-sitter-strdl build makes every
-- session use the checkout while leaving the plugin untouched.
local checkout = vim.fs.joinpath(vim.env.HOME, 'C0D3/STRUDEL/tree-sitter-strdl')
local runtime_dir = vim.fs.joinpath(vim.fn.stdpath('data'), 'strudel-dev')

local function notify(message, level)
  vim.schedule(function()
    vim.notify(message, level, { title = 'strdl.nvim' })
  end)
end

local function use_local_parser()
  local library = vim.fs.joinpath(checkout, 'libtree-sitter-strudel.so')
  if vim.fn.filereadable(library) == 0 then
    notify(('Local Strudel parser missing: %s (run make there)'):format(library), vim.log.levels.WARN)
    return
  end

  local parser = vim.fs.joinpath(runtime_dir, 'parser', 'strudel.so')
  vim.fn.mkdir(vim.fs.dirname(parser), 'p')

  local stat = vim.uv.fs_lstat(parser)
  if stat and stat.type ~= 'link' then
    notify(('Refusing to replace non-symlink parser: %s'):format(parser), vim.log.levels.ERROR)
    return
  end

  if vim.uv.fs_readlink(parser) ~= library then
    if stat then
      vim.uv.fs_unlink(parser)
    end
    local ok, err = vim.uv.fs_symlink(library, parser)
    if not ok then
      notify(('Could not link local Strudel parser: %s'):format(err), vim.log.levels.ERROR)
      return
    end
  end

  local package_json = vim.fs.joinpath(checkout, 'package.json')
  local file = io.open(package_json, 'r')
  if file then
    local content = file:read('*a')
    file:close()
    local ok, package = pcall(vim.json.decode, content)
    if ok and package.version then
      local version = io.open(vim.fs.joinpath(vim.fs.dirname(parser), 'strudel.version'), 'w')
      if version then
        version:write(package.version, '\n')
        version:close()
      end
    end
  end

  vim.opt.runtimepath:prepend(runtime_dir)
end

return {
  'PedroZappa/strdl-nvim',
  main = 'strdl',
  -- ftdetect must run before FileType; do not lazy-load on FileType alone.
  lazy = false,
  -- Runs before the plugin's `plugin/strdl.lua` registers the parser.
  init = use_local_parser,
  opts = { config_version = 1 },
}
