vim.pack.add({
  'https://github.com/MunifTanjim/nui.nvim',
  'https://github.com/folke/noice.nvim',
})

require('noice').setup({
  cmdline = {
    enabled = true,
    view = 'cmdline_popup',
  },
  popupmenu = {
    enabled = true,
  },
  lsp = {
    progress = { enabled = false },
    override = {
      ['vim.lsp.util.convert_input_to_markdown_lines'] = true,
      ['vim.lsp.util.stylize_markdown'] = true,
    },
  },
  presets = {
    command_palette = true,
    long_message_to_split = true,
  },
})
