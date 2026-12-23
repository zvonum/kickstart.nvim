vim.pack.add({
  "https://github.com/nvim-lualine/lualine.nvim",
})

local cyan_tokyonight = {
  normal = {
    a = { bg = "#00ffff", fg = "#000000", gui = "bold" },
    b = { bg = "#292e42", fg = "#00ffff" },
    c = { bg = "#161822", fg = "#c0caf5" },
  },
  insert = {
    a = { bg = "#9ece6a", fg = "#000000", gui = "bold" },
    b = { bg = "#292e42", fg = "#9ece6a" },
    c = { bg = "#161822", fg = "#c0caf5" },
  },
  visual = {
    a = { bg = "#bb9af7", fg = "#000000", gui = "bold" },
    b = { bg = "#292e42", fg = "#bb9af7" },
    c = { bg = "#161822", fg = "#c0caf5" },
  },
  replace = {
    a = { bg = "#f7768e", fg = "#000000", gui = "bold" },
    b = { bg = "#292e42", fg = "#f7768e" },
    c = { bg = "#161822", fg = "#c0caf5" },
  },
  command = {
    a = { bg = "#e0af68", fg = "#000000", gui = "bold" },
    b = { bg = "#292e42", fg = "#e0af68" },
    c = { bg = "#161822", fg = "#c0caf5" },
  },
  inactive = {
    a = { bg = "#161822", fg = "#737aa2" },
    b = { bg = "#161822", fg = "#737aa2" },
    c = { bg = "#161822", fg = "#737aa2" },
  },
}

require("lualine").setup({
  options = {
    theme = cyan_tokyonight,
    component_separators = { left = "", right = "" },
    section_separators = { left = "", right = "" },
    globalstatus = true,
  },
  sections = {
    lualine_a = { "mode" },
    lualine_b = { "branch", "diff", "diagnostics" },
    lualine_c = { { "filename", path = 1 } },
    lualine_x = { "filetype" },
    lualine_y = { "progress" },
    lualine_z = { "location" },
  },
})
