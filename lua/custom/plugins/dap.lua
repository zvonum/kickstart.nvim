vim.pack.add {
  'https://github.com/mfussenegger/nvim-dap',
  'https://github.com/rcarriga/nvim-dap-ui',
  'https://github.com/nvim-neotest/nvim-nio',
}

local dap = require 'dap'
local dapui = require 'dapui'

dapui.setup {
  controls = {
    enabled = true,
    element = 'repl',
  },
  layouts = {
    {
      elements = {
        { id = 'scopes', size = 0.35 },
        { id = 'breakpoints', size = 0.20 },
        { id = 'stacks', size = 0.20 },
        { id = 'watches', size = 0.25 },
      },
      position = 'left',
      size = 36,
    },
    {
      elements = {
        { id = 'repl', size = 0.6 },
        { id = 'console', size = 0.4 },
      },
      position = 'bottom',
      size = 10,
    },
  },
}

dap.listeners.after.event_initialized['dapui_config'] = dapui.open
dap.listeners.before.event_terminated['dapui_config'] = dapui.close
dap.listeners.before.event_exited['dapui_config'] = dapui.close

dap.adapters.gdb = {
  type = 'executable',
  command = 'gdb',
  args = { '--interpreter=dap', '--eval-command', 'set print pretty on' },
}

local last_program = nil

local function find_executable()
  if last_program and vim.fn.executable(last_program) == 1 then return last_program end

  local cwd = vim.fn.getcwd()
  local project = vim.fn.fnamemodify(cwd, ':t')
  local candidates = {
    cwd .. '/out/build/clang-debug/bin/' .. project,
    cwd .. '/build/' .. project,
    cwd .. '/' .. project,
    cwd .. '/build/main',
    cwd .. '/main',
    cwd .. '/a.out',
  }

  for _, path in ipairs(candidates) do
    if vim.fn.filereadable(path) == 1 and vim.fn.executable(path) == 1 then
      last_program = path
      return path
    end
  end

  local matches = vim.fn.glob(cwd .. '/out/build/*/bin/' .. project, false, true)
  for _, path in ipairs(matches) do
    if vim.fn.filereadable(path) == 1 and vim.fn.executable(path) == 1 then
      last_program = path
      return path
    end
  end

  local picked = vim.fn.input('Path to executable: ', cwd .. '/', 'file')
  if picked ~= '' then last_program = picked end
  return picked
end

dap.configurations.c = {
  {
    name = 'Launch',
    type = 'gdb',
    request = 'launch',
    program = find_executable,
    cwd = '${workspaceFolder}',
    stopAtBeginningOfMainSubprogram = false,
  },
}

vim.keymap.set('n', '<leader>db', dap.toggle_breakpoint, { desc = 'Debug: Toggle breakpoint' })
vim.keymap.set('n', '<leader>du', dapui.toggle, { desc = 'Debug: Toggle UI' })
vim.keymap.set('n', '<leader>dE', function()
  last_program = nil
  dap.continue()
end, { desc = 'Debug: Choose executable and run' })
vim.keymap.set('n', '<F5>', dap.continue, { desc = 'Debug: Start/Continue' })
vim.keymap.set('n', '<F10>', dap.step_over, { desc = 'Debug: Step over' })
vim.keymap.set('n', '<F11>', dap.step_into, { desc = 'Debug: Step into' })
vim.keymap.set('n', '<F12>', dap.step_out, { desc = 'Debug: Step out' })
