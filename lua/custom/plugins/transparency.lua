local function set_transparent()
  local groups = {
    'Normal',
    'NormalNC',
    'NormalFloat',
    'FloatBorder',
    'FloatTitle',
    'SignColumn',
    'FoldColumn',
    'EndOfBuffer',
    'MsgArea',
    'StatusLine',
    'StatusLineNC',
    'TabLineFill',
    'NeoTreeNormal',
    'NeoTreeNormalNC',
    'NeoTreeEndOfBuffer',
    'TelescopeNormal',
    'TelescopeBorder',
    'TelescopePromptNormal',
    'TelescopePromptBorder',
    'WhichKeyFloat',
  }
  for _, group in ipairs(groups) do
    vim.api.nvim_set_hl(0, group, { bg = 'NONE', ctermbg = 'NONE' })
  end
end

vim.api.nvim_create_autocmd('ColorScheme', {
  group = vim.api.nvim_create_augroup('CustomTransparency', { clear = true }),
  callback = set_transparent,
})

set_transparent()

return {}
