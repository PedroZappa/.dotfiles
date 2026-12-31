local M = {}

-- Launch the debug adapter for the current filetype with a chosen executable and args.
function M.start_with_args()
  local dap = require("dap")
  local filetype = vim.bo.filetype
  -- Map filetypes to debug adapter types
  local adapter_map = {
    c = "codelldb",
    cpp = "codelldb",
    bash = "bash-debug-adapter",
    python = "debugpy",
    -- Add more mappings as needed
  }
  -- Get the debug adapter type for the current filetype
  local adapter_type = adapter_map[filetype]
  if not adapter_type then
    print("No debug adapter for filetype: " .. filetype)
    return
  end
  -- Check for makefile in the current working directory
  local makefile_exists = vim.fn.filereadable("makefile") == 1 or vim.fn.filereadable("Makefile") == 1
  if makefile_exists then
    -- Run make command
    local make_result = vim.fn.system("make")
    print(make_result)

    -- Check if make was successful
    if vim.v.shell_error ~= 0 then
      print("Make command failed. Do you want to continue? (y/n)")
      local continue = vim.fn.input(""):lower()
      if continue ~= "y" then
        print("Debugging cancelled.")
        return
      end
    end
  else
    print("No makefile found in the current directory. Skipping make command.")
  end
  -- Prompt user for program and arguments
  local program = vim.fn.input("Path to executable: ", vim.fn.getcwd() .. "/", "file")

  -- Ask if arguments are in a file or should be entered as a string
  local arg_source = vim.fn.input("Load arguments from file (f) or enter as string (s)? ")
  local args = {}

  if arg_source:lower() == "f" then
    -- Load arguments from file
    local arg_file = vim.fn.input("Path to arguments file: ", vim.fn.getcwd() .. "/", "file")
    table.insert(args, arg_file)
  else
    local arg_str = vim.fn.input("Arguments: ")
    args = vim.split(arg_str, " ")
  end

  local config = {
    type = adapter_type,
    request = "launch",
    program = program,
    args = args,
    cwd = "${workspaceFolder}",
  }
  dap.run(config)
end

return M
