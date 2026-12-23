vim.pack.add({
  'https://github.com/Bekaboo/dropbar.nvim',
  'https://github.com/nvim-treesitter/nvim-treesitter-context',
})

require('dropbar').setup({})

require('treesitter-context').setup({
  max_lines = 3,
})
