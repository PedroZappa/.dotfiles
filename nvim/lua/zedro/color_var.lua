--- Custom nvim-colorizer.lua parser that shades identifiers holding a hex color.
local M = {}

local SUPPORTED_FILETYPES = {
  javascript = true,
  javascriptreact = true,
  typescript = true,
  typescriptreact = true,
  sh = true,
  bash = true,
  zsh = true,
  tmux = true,
}

local SHADE_NODE_TYPES = {
  identifier = true,
  property_identifier = true,
  variable_name = true,
}

local DECLARATION_NODE_TYPES = {
  variable_declarator = true,
  pair = true,
  variable_assignment = true,
}

local JS_QUERY = [[
(variable_declarator
  name: (identifier) @name
  value: (string) @value)

(pair
  key: (property_identifier) @name
  value: (string) @value)
]]

local SH_QUERY = [[
(variable_assignment
  name: (variable_name) @name
  value: [(raw_string) (string) (word)] @value)
]]

local QUERIES = {
  javascript = JS_QUERY,
  js = JS_QUERY,
  javascriptreact = JS_QUERY,
  jsx = JS_QUERY,
  typescript = JS_QUERY,
  ts = JS_QUERY,
  typescriptreact = JS_QUERY,
  tsx = JS_QUERY,
  bash = SH_QUERY,
  sh = SH_QUERY,
}

local query_cache = {}

local function get_query(lang)
  if query_cache[lang] == nil then
    local source = QUERIES[lang]
    if source then
      local ok, query = pcall(vim.treesitter.query.parse, lang, source)
      query_cache[lang] = ok and query or false
    else
      query_cache[lang] = false
    end
  end
  return query_cache[lang] or nil
end

--- Normalize a hex literal (optionally quoted and/or ##-prefixed) to 6-digit RGB.
local function extract_hex(raw)
  local inner = raw:match('^["\'](.-)["\']$') or raw
  local hex = inner:match('^#+(%x+)$')
  if not hex then
    return nil
  end
  if #hex == 3 or #hex == 4 then
    hex = hex:sub(1, 1):rep(2) .. hex:sub(2, 2):rep(2) .. hex:sub(3, 3):rep(2)
  elseif #hex == 6 or #hex == 8 then
    hex = hex:sub(1, 6)
  else
    return nil
  end
  return hex:lower()
end

---@return boolean true when a tree-sitter query was available for any tree
local function scan_treesitter(bufnr, defs)
  local ok, parser = pcall(vim.treesitter.get_parser, bufnr)
  if not ok or not parser or not parser:parse() then
    return false
  end

  local matched = false
  parser:for_each_tree(function(tree, lang_tree)
    local query = get_query(lang_tree:lang())
    if query then
      matched = true
      for _, match in query:iter_matches(tree:root(), bufnr, 0, -1) do
        local name_node, value_node
        for id, nodes in pairs(match) do
          local capture = query.captures[id]
          local node = nodes[1] or nodes
          if capture == "name" then
            name_node = node
          elseif capture == "value" then
            value_node = node
          end
        end
        if name_node and value_node then
          local name = vim.treesitter.get_node_text(name_node, bufnr)
          local hex = extract_hex(vim.treesitter.get_node_text(value_node, bufnr))
          if name and hex then
            defs[name] = hex
          end
        end
      end
    end
  end)
  return matched
end

local function scan_regex(bufnr, defs)
  for _, line in ipairs(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)) do
    for name, raw in line:gmatch('([%a_][%w_]*)%s*[:=]%s*(["\']?##?%x+["\']?)') do
      local hex = extract_hex(raw)
      if hex then
        defs[name] = hex
      end
    end
  end
end

--- Rebuild the buffer's variable -> hex map.
function M.refresh(bufnr, state)
  if not vim.api.nvim_buf_is_valid(bufnr) then
    return
  end
  state.defs = {}
  if not SUPPORTED_FILETYPES[vim.bo[bufnr].filetype] then
    return
  end
  if not scan_treesitter(bufnr, state.defs) then
    scan_regex(bufnr, state.defs)
  end
end

local prefix_bytes, prefixes = {}, {}
for _, range in ipairs({ { string.byte("A"), string.byte("Z") }, { string.byte("a"), string.byte("z") } }) do
  for byte = range[1], range[2] do
    prefix_bytes[#prefix_bytes + 1] = byte
    prefixes[#prefixes + 1] = string.char(byte)
  end
end
prefix_bytes[#prefix_bytes + 1] = string.byte("_")
prefixes[#prefixes + 1] = "_"

M.parser = {
  name = "color_var",
  -- byte+prefix dispatch: cheap O(1) filtering without blocking built-in parsers
  prefix_bytes = prefix_bytes,
  prefixes = prefixes,
  state_factory = function()
    return { defs = {}, autocmd = nil }
  end,
  setup = function(ctx)
    local state = ctx.state
    -- Re-attaching calls setup again; replace our previous autocmd.
    if state.autocmd then
      pcall(vim.api.nvim_del_autocmd, state.autocmd)
    end
    M.refresh(ctx.bufnr, state)
    -- Registered before colorizer's own TextChanged autocmds, so definitions
    -- are up to date when colorizer re-parses the visible lines.
    state.autocmd = vim.api.nvim_create_autocmd(
      { "TextChanged", "TextChangedI", "InsertLeave", "BufWritePost", "FileType" },
      {
        buffer = ctx.bufnr,
        callback = function()
          M.refresh(ctx.bufnr, state)
        end,
      }
    )
  end,
  teardown = function(ctx)
    local state = ctx.state
    if state.autocmd then
      pcall(vim.api.nvim_del_autocmd, state.autocmd)
      state.autocmd = nil
    end
    state.defs = {}
  end,
  parse = function(ctx)
    local defs = ctx.state and ctx.state.defs
    if not defs or not next(defs) then
      return nil
    end
    local name = ctx.line:match("^([%a_][%w_]*)", ctx.col)
    local hex = name and defs[name]
    if not hex then
      return nil
    end
    -- Exclude comments and string literals; when no TS parser is available
    -- (regex fallback), allow the match.
    local node = vim.treesitter.get_node({
      bufnr = ctx.bufnr,
      pos = { ctx.line_nr, ctx.col - 1 },
    })
    if node then
      if not SHADE_NODE_TYPES[node:type()] then
        return nil
      end
      -- The literal value on a declaration is already highlighted by colorizer,
      -- so don't shade the key as well.
      local parent = node:parent()
      if parent and DECLARATION_NODE_TYPES[parent:type()] then
        local value = parent:field("value")[1]
        if value and extract_hex(vim.treesitter.get_node_text(value, ctx.bufnr)) then
          return nil
        end
      end
    elseif ctx.line:match('^%s*[:=]%s*["\']?##?%x+["\']?', ctx.col + #name)
      or ctx.line:match("^%s*#%s")
    then
      return nil
    end
    return #name, hex
  end,
}

return M
