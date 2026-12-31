vim.pack.add {
  'https://github.com/mfussenegger/nvim-dap',
  'https://github.com/rcarriga/nvim-dap-ui',
  'https://github.com/nvim-neotest/nvim-nio',
}

local dap = require 'dap'
local dapui = require 'dapui'
local uv = vim.uv or vim.loop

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

dap.adapters.lldb = {
  type = 'executable',
  command = 'lldb-dap',
  name = 'lldb',
}

local last_program = {}
local last_source_dir = nil
local force_pick = false

vim.api.nvim_create_autocmd('BufEnter', {
  group = vim.api.nvim_create_augroup('custom_dap_track_source', { clear = true }),
  callback = function(args)
    if vim.bo[args.buf].buftype ~= '' then return end
    local name = vim.api.nvim_buf_get_name(args.buf)
    if name == '' then return end
    local dir = vim.fs.dirname(name)
    if dir and dir ~= '' and uv.fs_stat(dir) then last_source_dir = dir end
  end,
})

local function normalize_dir(path)
  if not path or path == '' then return nil end
  path = vim.fs.normalize(path)
  return (path:gsub('/+$', ''))
end

local function buf_real_dir(bufnr)
  if not bufnr or not vim.api.nvim_buf_is_valid(bufnr) then return nil end
  if vim.bo[bufnr].buftype ~= '' then return nil end
  local name = vim.api.nvim_buf_get_name(bufnr)
  if name == '' then return nil end
  local dir = vim.fs.dirname(name)
  if dir and dir ~= '' and uv.fs_stat(dir) then return dir end
  return nil
end

local function find_start_dir()
  local dir = buf_real_dir(0)
  if dir then return dir end
  if last_source_dir and uv.fs_stat(last_source_dir) then return last_source_dir end
  for _, win in ipairs(vim.api.nvim_list_wins()) do
    dir = buf_real_dir(vim.api.nvim_win_get_buf(win))
    if dir then return dir end
  end
  return vim.fn.getcwd()
end

local function find_project_root()
  local start = find_start_dir()
  local root = vim.fs.root(start, { 'CMakePresets.json', 'CMakeUserPresets.json' })
    or vim.fs.root(start, { '.clangd', 'compile_commands.json', 'CMakeLists.txt', '.git' })
    or vim.fn.getcwd()
  return normalize_dir(root) or root
end

local non_exe_patterns = {
  '%.so$',
  '%.so%.[%d%.]+$',
  '%.dylib$',
  '%.dll$',
  '%.a$',
  '%.o$',
  '%.obj$',
  '%.cmake$',
  '%.ninja$',
  '%.sh$',
  '%.py$',
  '%.pl$',
  '%.rb$',
  '%.fish$',
  '%.txt$',
  '%.md$',
  '%.json$',
  '%.toml$',
  '%.ya?ml$',
  '%.h$',
  '%.hpp$',
  '%.c$',
  '%.cpp$',
  '%.cc$',
  '%.cxx$',
  '%.lua$',
}

local function has_native_magic(path)
  local sys = uv.os_uname().sysname
  if sys ~= 'Linux' and sys ~= 'Darwin' then return true end
  local fd = uv.fs_open(path, 'r', 438)
  if not fd then return false end
  local header = uv.fs_read(fd, 4, 0)
  uv.fs_close(fd)
  if not header or #header < 4 then return false end
  if sys == 'Linux' then return header == '\x7fELF' end
  return header == '\xfe\xed\xfa\xce'
    or header == '\xfe\xed\xfa\xcf'
    or header == '\xce\xfa\xed\xfe'
    or header == '\xcf\xfa\xed\xfe'
    or header == '\xca\xfe\xba\xbe'
end

local function is_native_executable(path)
  if not path or path == '' then return false end
  local stat = uv.fs_stat(path)
  if not stat or stat.type ~= 'file' then return false end
  if vim.fn.executable(path) ~= 1 then return false end
  local lower = vim.fs.basename(path):lower()
  for _, pat in ipairs(non_exe_patterns) do
    if lower:match(pat) then return false end
  end
  return has_native_magic(path)
end

local function preset_priority(name)
  local lower = (name or ''):lower()
  if lower == 'clang-debug' then return 10 end
  if lower:find('debug', 1, true) then return 20 end
  if lower == 'dev' or lower:find('dev', 1, true) then return 30 end
  if lower == 'ide' then return 40 end
  if lower:find('relwithdebinfo', 1, true) then return 50 end
  if lower:find('release', 1, true) then return 90 end
  return 60
end

local function read_json_file(path)
  local stat = uv.fs_stat(path)
  if not stat or stat.type ~= 'file' then return nil end
  local ok_read, lines = pcall(vim.fn.readfile, path)
  if not ok_read or not lines then return nil end
  local ok_decode, data = pcall(vim.json.decode, table.concat(lines, '\n'))
  if not ok_decode or type(data) ~= 'table' then return nil end
  return data
end

local function resolve_preset_binary_dir(preset, presets_by_name, seen)
  if not preset then return nil end
  if preset.binaryDir and preset.binaryDir ~= '' then return preset.binaryDir end
  if not preset.inherits then return nil end
  seen = seen or {}
  if seen[preset.name] then return nil end
  seen[preset.name] = true
  local parents = type(preset.inherits) == 'table' and preset.inherits or { preset.inherits }
  for _, parent_name in ipairs(parents) do
    local dir = resolve_preset_binary_dir(presets_by_name[parent_name], presets_by_name, seen)
    if dir then return dir end
  end
  return nil
end

local function read_cmake_preset_dirs(root)
  local presets_by_name = {}
  local has_clang_debug = false
  for _, filename in ipairs { 'CMakePresets.json', 'CMakeUserPresets.json' } do
    local data = read_json_file(vim.fs.joinpath(root, filename))
    if data and type(data.configurePresets) == 'table' then
      for _, preset in ipairs(data.configurePresets) do
        if type(preset) == 'table' and type(preset.name) == 'string' then
          presets_by_name[preset.name] = preset
          if preset.name == 'clang-debug' then has_clang_debug = true end
        end
      end
    end
  end

  local entries = {}
  for name, preset in pairs(presets_by_name) do
    if not preset.hidden then
      local raw_dir = resolve_preset_binary_dir(preset, presets_by_name)
      if type(raw_dir) == 'string' and raw_dir ~= '' then
        local expanded = raw_dir:gsub('${sourceDir}', root):gsub('${presetName}', name)
        if not expanded:find('${', 1, true) then
          if not vim.startswith(expanded, '/') then expanded = vim.fs.joinpath(root, expanded) end
          expanded = normalize_dir(expanded)
          if expanded then
            table.insert(entries, {
              name = name,
              dir = expanded,
              priority = preset_priority(name),
            })
          end
        end
      end
    end
  end

  table.sort(entries, function(a, b)
    if a.priority ~= b.priority then return a.priority < b.priority end
    return a.name < b.name
  end)

  return entries, has_clang_debug
end

local function read_cmake_names(root)
  local path = vim.fs.joinpath(root, 'CMakeLists.txt')
  local stat = uv.fs_stat(path)
  local info = {
    dir_name = vim.fs.basename(root),
    project_name = nil,
    targets = {},
  }
  if not stat or stat.type ~= 'file' then return info end
  local ok, lines = pcall(vim.fn.readfile, path)
  if not ok or not lines then return info end
  for _, line in ipairs(lines) do
    local code = line:gsub('#.*$', '')
    if not info.project_name then
      local proj = code:match 'project%s*%(%s*([%w_%.%-]+)'
      if proj and not proj:find '^%$' then info.project_name = proj end
    end
    local target = code:match 'add_executable%s*%(%s*([%w_%.%-]+)'
    if target and not target:find '^%$' then info.targets[target:lower()] = true end
  end
  return info
end

local function build_search_dirs(root)
  local dirs = {}
  local seen = {}
  local function add(dir, priority, is_root)
    dir = normalize_dir(dir)
    if not dir or seen[dir] then return end
    local stat = uv.fs_stat(dir)
    if not stat or stat.type ~= 'directory' then return end
    seen[dir] = true
    table.insert(dirs, { path = dir, priority = priority, is_root = is_root or false })
  end

  add(vim.fs.joinpath(root, 'out', 'build', 'clang-debug', 'bin'), 10)
  add(vim.fs.joinpath(root, 'out', 'build', 'clang-debug'), 11)

  local preset_entries, has_clang_debug = read_cmake_preset_dirs(root)
  for _, entry in ipairs(preset_entries) do
    add(vim.fs.joinpath(entry.dir, 'bin'), entry.priority)
    add(entry.dir, entry.priority + 1)
  end

  for _, item in ipairs {
    { 'debug', 20 },
    { 'dev', 30 },
    { 'ide', 40 },
  } do
    add(vim.fs.joinpath(root, 'out', 'build', item[1], 'bin'), item[2])
    add(vim.fs.joinpath(root, 'out', 'build', item[1]), item[2] + 1)
  end

  local out_build = vim.fs.joinpath(root, 'out', 'build')
  if uv.fs_stat(out_build) then
    local discovered = {}
    for name, kind in vim.fs.dir(out_build) do
      if kind == 'directory' then table.insert(discovered, { name = name, priority = preset_priority(name) }) end
    end
    table.sort(discovered, function(a, b)
      if a.priority ~= b.priority then return a.priority < b.priority end
      return a.name < b.name
    end)
    for _, entry in ipairs(discovered) do
      add(vim.fs.joinpath(out_build, entry.name, 'bin'), entry.priority)
      add(vim.fs.joinpath(out_build, entry.name), entry.priority + 1)
    end
  end

  add(vim.fs.joinpath(root, 'build', 'bin'), 70)
  add(vim.fs.joinpath(root, 'build'), 71)
  add(root, 100, true)

  table.sort(dirs, function(a, b) return a.priority < b.priority end)

  return dirs, has_clang_debug
end

local function is_test_binary(name)
  local lower = name:lower()
  return lower:match '_tests?$' ~= nil or lower:match '_tests?_' ~= nil or lower:match '^tests?_' ~= nil
end

local function collect_executables(root)
  local info = read_cmake_names(root)
  local dir_lower = (info.dir_name or ''):lower()
  local proj_lower = info.project_name and info.project_name:lower() or nil
  local search_dirs, has_clang_debug = build_search_dirs(root)
  local candidates = {}
  local seen = {}

  for _, d in ipairs(search_dirs) do
    for name, kind in vim.fs.dir(d.path) do
      if kind == 'file' or kind == 'link' then
        local lower = name:lower()
        local is_dir_match = dir_lower ~= '' and lower == dir_lower
        local is_proj_match = proj_lower ~= nil and lower == proj_lower
        local is_target = info.targets[lower] == true
        local root_allowed = is_dir_match or is_proj_match or is_target or lower == 'main' or lower == 'a.out'

        if not d.is_root or root_allowed then
          local full = vim.fs.joinpath(d.path, name)
          if not seen[full] and is_native_executable(full) then
            seen[full] = true
            local rel = full
            if vim.startswith(full, root .. '/') then rel = full:sub(#root + 2) end
            table.insert(candidates, {
              path = full,
              dir = d.path,
              rel = rel,
              name = name,
              priority = d.priority,
              is_exact = is_dir_match or is_proj_match,
              is_target = is_target,
              is_test = is_test_binary(name),
            })
          end
        end
      end
    end
  end

  table.sort(candidates, function(a, b)
    if a.priority ~= b.priority then return a.priority < b.priority end
    if a.is_exact ~= b.is_exact then return a.is_exact end
    if a.is_test ~= b.is_test then return not a.is_test end
    if a.is_target ~= b.is_target then return a.is_target end
    return a.name < b.name
  end)

  return candidates, has_clang_debug
end

local function auto_pick_candidate(candidates)
  if #candidates == 0 then return nil end
  if #candidates == 1 then return candidates[1].path end

  local best = candidates[1]
  local same_dir = {}
  for _, c in ipairs(candidates) do
    if c.dir == best.dir then table.insert(same_dir, c) end
  end

  if #same_dir == 1 then return best.path end

  local exact_count = 0
  local non_test_count = 0
  local non_test_path = nil
  for _, c in ipairs(same_dir) do
    if c.is_exact then exact_count = exact_count + 1 end
    if not c.is_test then
      non_test_count = non_test_count + 1
      non_test_path = c.path
    end
  end

  if best.is_exact and exact_count == 1 then return best.path end
  if non_test_count == 1 then return non_test_path end
  return nil
end

local function prompt_manual_path(root, on_done)
  local default = root .. '/'
  local clang_debug_bin = vim.fs.joinpath(root, 'out', 'build', 'clang-debug', 'bin')
  if uv.fs_stat(clang_debug_bin) then default = clang_debug_bin .. '/' end
  local picked = vim.fn.input('Path to executable: ', default, 'file')
  if picked == '' then
    on_done(dap.ABORT)
    return
  end
  last_program[root] = picked
  on_done(picked)
end

local function resolve_program()
  local pick_manually = force_pick
  force_pick = false

  local root = find_project_root()
  if not pick_manually and last_program[root] and is_native_executable(last_program[root]) then return last_program[root] end

  local candidates, has_clang_debug = collect_executables(root)

  if not pick_manually then
    local auto = auto_pick_candidate(candidates)
    if auto then
      last_program[root] = auto
      return auto
    end
  end

  return coroutine.create(function(dap_coro)
    vim.schedule(function()
      if #candidates == 0 then
        local msg = ('No executable found in %s.'):format(root)
        if has_clang_debug then msg = msg .. ' Build it with: cmake --build --preset clang-debug' end
        vim.notify(msg, vim.log.levels.WARN)
        prompt_manual_path(root, function(result) coroutine.resume(dap_coro, result) end)
        return
      end

      local manual_sentinel = { label = 'Enter path manually...', manual = true }
      local items = vim.deepcopy(candidates)
      table.insert(items, manual_sentinel)

      vim.ui.select(items, {
        prompt = ('Select executable (%s):'):format(vim.fs.basename(root)),
        format_item = function(item) return item.manual and item.label or item.rel end,
      }, function(choice)
        if not choice then
          coroutine.resume(dap_coro, dap.ABORT)
          return
        end
        if choice.manual then
          prompt_manual_path(root, function(result) coroutine.resume(dap_coro, result) end)
          return
        end
        last_program[root] = choice.path
        coroutine.resume(dap_coro, choice.path)
      end)
    end)
  end)
end

dap.configurations.c = {
  {
    name = 'Launch',
    type = 'lldb',
    request = 'launch',
    program = resolve_program,
    cwd = find_project_root,
    stopOnEntry = false,
  },
}

dap.configurations.cpp = dap.configurations.c

vim.keymap.set('n', '<leader>db', dap.toggle_breakpoint, { desc = 'Debug: Toggle breakpoint' })
vim.keymap.set('n', '<leader>du', dapui.toggle, { desc = 'Debug: Toggle UI' })
vim.keymap.set('n', '<leader>dE', function()
  if not dap.session() then
    last_program[find_project_root()] = nil
    force_pick = true
  end
  dap.continue()
end, { desc = 'Debug: Choose executable and run' })
vim.keymap.set('n', '<F5>', dap.continue, { desc = 'Debug: Start/Continue' })
vim.keymap.set('n', '<F10>', dap.step_over, { desc = 'Debug: Step over' })
vim.keymap.set('n', '<F11>', dap.step_into, { desc = 'Debug: Step into' })
vim.keymap.set('n', '<F12>', dap.step_out, { desc = 'Debug: Step out' })
