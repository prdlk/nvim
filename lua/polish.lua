-- This will run last in the setup process.
-- Pure lua; anything that doesn't fit the normal config locations goes here.

-- <Leader>u UI toggles, mapped via Snacks.toggle so which-key shows the
-- snacks state icons/colors (see config.toggles). LSP-scoped keymaps live in
-- plugins/astrolsp.lua, where astrolsp gates them on server capabilities.
require("config.toggles").setup()

-- Publish this Neovim on its tmux pane for omp's Ctrl+G editor (see
-- config.omp_editor and scripts/omp-editor).
require("config.omp_editor").setup()

require("markdown-table-mode").setup {
  filetype = {
    "*.md",
    "*.mdx",
  },
  options = {
    insert = true, -- when typing "|"
    insert_leave = true, -- when leaving insert
    pad_separator_line = false, -- add space in separator line
    alig_style = "center", -- default, left, center, right
  },
}
