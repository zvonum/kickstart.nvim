vim.pack.add({
  'https://github.com/folke/snacks.nvim',
})

require('snacks').setup({
  explorer = {
    enabled = true,
    replace_netrw = true,
  },
  picker = {
    enabled = true,
  },
})

local function set_cyan_explorer()
  vim.api.nvim_set_hl(0, 'SnacksPickerInputBorder', { fg = '#00FFFF' })
  vim.api.nvim_set_hl(0, 'SnacksPickerInputTitle', { fg = '#00FFFF', bold = true })
  vim.api.nvim_set_hl(0, 'SnacksPickerBoxBorder', { fg = '#00FFFF' })
  vim.api.nvim_set_hl(0, 'SnacksPickerBoxTitle', { fg = '#00FFFF', bold = true })
  vim.api.nvim_set_hl(0, 'SnacksPickerPrompt', { fg = '#00FFFF', bold = true })
end

set_cyan_explorer()
vim.api.nvim_create_autocmd('ColorScheme', { callback = set_cyan_explorer })

vim.keymap.set('n', '<leader>e', function()
  Snacks.explorer()
end, { desc = 'Toggle Explorer' })
