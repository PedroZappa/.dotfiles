-- Development override for the Strudel parser.
--
-- strdl.nvim registers `parser/strudel.so` from 'runtimepath' before falling
-- back to its bootstrapped copy in stdpath('data'). Prepending a runtime
-- directory that links to the local tree-sitter-strdl build makes every
-- session use the checkout while leaving the plugin untouched.
local checkout = vim.fs.joinpath(vim.env.HOME, 'C0D3/STRUDEL/tree-sitter-strdl')
local runtime_dir = vim.fs.joinpath(vim.fn.stdpath('data'), 'strudel-dev')

-- `make` in the checkout emits .so on Linux and .dylib on macOS. Try the
-- platform's name first, then the other as a fallback.
local library_names = vim.uv.os_uname().sysname == 'Darwin'
  and { 'libtree-sitter-strudel.dylib', 'libtree-sitter-strudel.so' }
  or { 'libtree-sitter-strudel.so', 'libtree-sitter-strudel.dylib' }

local function notify(message, level)
  vim.schedule(function()
    vim.notify(message, level, { title = 'strdl.nvim' })
  end)
end

local function local_library()
  for _, name in ipairs(library_names) do
    local path = vim.fs.joinpath(checkout, name)
    if vim.fn.filereadable(path) == 1 then
      return path
    end
  end
end

local function use_local_parser()
  local library = local_library()
  if not library then
    local names = table.concat(library_names, ' / ')
    notify(('Local Strudel parser missing in %s (%s), run make there'):format(checkout, names), vim.log.levels.WARN)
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
