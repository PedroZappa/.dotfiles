-- Wrap the visual selection in HTML tags (pure Lua; no vim-surround dependency).
vim.api.nvim_create_user_command("WrapWithHtmlTag", function()
  local tag = vim.fn.input("Enter HTML tag: ")
  if tag == "" then
    return
  end
  local start_pos = vim.api.nvim_buf_get_mark(0, "<")
  local end_pos = vim.api.nvim_buf_get_mark(0, ">")
  local srow, scol = start_pos[1], start_pos[2] + 1
  local erow, ecol = end_pos[1], end_pos[2] + 1
  if srow < 1 or erow < srow then
    vim.notify("WrapWithHtmlTag requires a visual selection", vim.log.levels.WARN)
    return
  end
  local lines = vim.api.nvim_buf_get_lines(0, srow - 1, erow, false)
  if #lines == 0 then
    return
  end
  if vim.o.selection == "exclusive" then
    ecol = ecol - 1
  end
  ecol = math.min(ecol, #lines[#lines])
  local open_tag, close_tag = "<" .. tag .. ">", "</" .. tag .. ">"
  if srow == erow then
    local line = lines[1]
    lines[1] = line:sub(1, scol - 1) .. open_tag .. line:sub(scol, ecol) .. close_tag .. line:sub(ecol + 1)
  else
    lines[1] = lines[1]:sub(1, scol - 1) .. open_tag .. lines[1]:sub(scol)
    local last = lines[#lines]
    lines[#lines] = last:sub(1, ecol) .. close_tag .. last:sub(ecol + 1)
  end
  vim.api.nvim_buf_set_lines(0, srow - 1, erow, false, lines)
end, { range = true })
