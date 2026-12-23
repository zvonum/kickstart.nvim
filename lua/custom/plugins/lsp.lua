local mason_packages = {
  'pyright',
  'typescript-language-server',
  'html-lsp',
  'css-lsp',
}

local mr = require('mason-registry')
mr.refresh(function()
  for _, name in ipairs(mason_packages) do
    local ok, pkg = pcall(mr.get_package, name)
    if ok and not pkg:is_installed() then
      pkg:install()
    end
  end
end)

local function resolve_clangd_cdb(root_dir)
  if not root_dir or root_dir == '' then
    return nil
  end
  local dot_clangd = vim.fs.joinpath(root_dir, '.clangd')
  if vim.uv.fs_stat(dot_clangd) then
    for line in io.lines(dot_clangd) do
      local cdb = line:match('^%s*CompilationDatabase:%s*(.-)%s*$')
      if cdb and cdb ~= '' then
        cdb = cdb:gsub('^[\'"]', ''):gsub('[\'"]$', '')
        local resolved = vim.startswith(cdb, '/') and cdb or vim.fs.joinpath(root_dir, cdb)
        if vim.uv.fs_stat(vim.fs.joinpath(resolved, 'compile_commands.json')) then
          return resolved
        end
      end
    end
  end
  for _, rel in ipairs({ 'out/build/ide', 'build' }) do
    local candidate = vim.fs.joinpath(root_dir, rel)
    if vim.uv.fs_stat(vim.fs.joinpath(candidate, 'compile_commands.json')) then
      return candidate
    end
  end
  return nil
end

vim.lsp.config('clangd', {
  root_markers = {
    { 'CMakePresets.json' },
    { '.clangd', 'compile_commands.json', '.git' },
  },
  cmd = function(dispatchers, config)
    local cmd = {
      '/usr/bin/clangd',
      '--background-index',
      '--clang-tidy',
      '--header-insertion=iwyu',
      '--completion-style=detailed',
      '--function-arg-placeholders=1',
      '--fallback-style=llvm',
      '--experimental-modules-support',
    }
    local cdb = resolve_clangd_cdb(config and config.root_dir)
    if cdb then
      table.insert(cmd, '--compile-commands-dir=' .. cdb)
    end
    return vim.lsp.rpc.start(cmd, dispatchers, {
      cwd = config and config.cmd_cwd or (config and config.root_dir),
      env = config and config.cmd_env,
    })
  end,
})

vim.lsp.enable({
  'clangd',
  'pyright',
  'ts_ls',
  'html',
  'cssls',
})
