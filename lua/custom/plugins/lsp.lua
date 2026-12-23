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

vim.lsp.config('clangd', {
  cmd = {
    'clangd',
    '--background-index',
    '--clang-tidy',
    '--header-insertion=iwyu',
    '--completion-style=detailed',
    '--function-arg-placeholders=1',
    '--fallback-style=llvm',
    '--experimental-modules-support',
  },
})

vim.lsp.enable({
  'clangd',
  'pyright',
  'ts_ls',
  'html',
  'cssls',
})
