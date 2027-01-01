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
  dev = true,
  main = 'strdl',
  -- ftdetect must run before FileType; do not lazy-load on FileType alone.
  lazy = false,
  -- Runs before the plugin's `plugin/strdl.lua` registers the parser.
  init = use_local_parser,
  opts = {
  config_version = 1,
  filetype = 'strudel',
  extensions = { 'strudel', 'strdl' },

  parser = {
    abi = 15,
    -- Omit pin so strdl.nvim uses its current validated parser pin.
    language = 'strudel',
    scope = 'source.strdl',
    auto_install = false,
  },

  lsp = {
    enable = true,
    cmd = { 'strudel-lsp-server' },
    root_markers = { 'package.json', '.git' },
    settings = {
      strudelLsp = {
        diagnostics = { enabled = true, severity = {} },
        inlayHints = { enabled = false },
      },
    },
    completion = { autotrigger = true },
    semantic_tokens = true,
    folding = 'treesitter',
  },

  debug = { enable = false, level = 'info', include_code = false },

  runtime = {
    enable = true,
    provider = 'headless', -- 'headless' | 'custom' | 'noop'
    default_session = 'default',
    protocol = 'strdl/1',
    auto_connect = true,
    reconnect = true,
    timeout_ms = 10000,
    auto_eval = false,
    helper = false, -- false | { path = string }
    adapter = false, -- false | user-supplied provider table
    engine = {
      mode = 'hidden',
      url = false,
      chromium = '/usr/bin/chromium',
      launch_args = {},
      cdp_port = 0,
      autoplay_gesture = false, -- false | 'prompt'
      headless_browser = true,
    },
    eval = {
      fragment_context = 'definitions', -- 'none' | 'definitions' | 'full'
      autostart = true,
      should_hush = { buffer = true, fragment = false },
      auto_eval_mode = 'refresh_only', -- 'refresh_only' | 'autostart'
      on_save = true,
      in_flight = 'latest',
      debounce_ms = 250,
    },
    history = { max_entries = 200 },
    safety = { require_parse_ok = true, max_code_bytes = 65536 },
    performance = { eval_budget_ms = 16, frame_budget_ms = 4, track_metrics = true },
    audio = {
      gain = 1.0,
      output_latency_ms = 20,
      max_polyphony = 16,
      multi_channel_orbits = false,
      audio_device_name = false,
      disable_worklets = false,
    },
    io = {
      osc = { enable = false, host = '127.0.0.1', port = 8080 },
      midi = { enable = false },
      export = { dir = '.strdl/export', wav = true, png = true, events = true },
    },
  },

  visual = {
    enable = false,
    inline = { image_backend = 'vim.ui.img' },
    image = { fps = 12, max_frame_bytes = 1048576 },
    source_highlight = {
      enable = true,
      highlight = 'StrdlVisualSource',
      max_entries = 256,
      fps = 30,
    },
  },

  snippets = { dirs = {}, builtin = true, trust_external = 'warn' },
  workspace = {
    config_file = '.strdl/config.json',
    sample_root = 'samples',
    store_state = true,
  },
  session = { persist = false },

  reference = {
    sidebar = {
      enable = true,
      width = 54,
      follow_cursor = true,
      default_section = 'reference',
      icons = true,
      relative_numbers = true,
    },
  },

  editor = {
    enable = false,
    providers = {
      lsp = true,
      treesitter = true,
      inspector = false,
      formatter = false,
      reference = false,
    },
    runtime_visual = true,
    navigation = false,
    documentation = false,
    semantic_highlights = false,
    panels = false,
  },

  diagnostics = {
    update_in_insert = false,
    virtual_text = 'current_line',
    signs = true,
  },
  keymaps = { enable = true, textobjects = false },
  ui = {
    statusline = true,
    eval_marks = true,
    eval_mark_ttl_ms = 1500,
    logs = 'quickfix', -- 'quickfix' | 'scratch'
  },
},
}
