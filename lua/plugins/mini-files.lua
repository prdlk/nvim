--- mini.files, the file tree (config.mini_files): <C-e> toggles it at the
--- current file. It also takes over directory buffers (`nvim <dir>`,
--- `:e <dir>`): the first one loads it and is handed to its own handler.
--- @module plugins.mini-files

---@type LazySpec
return {
  "nvim-mini/mini.files",
  dependencies = { "nvim-mini/mini.icons" },
  keys = {
    { "<C-e>", function() require("config.mini_files").toggle() end, desc = "File tree (mini.files)" },
  },
  init = function()
    vim.api.nvim_create_autocmd("BufEnter", {
      group = vim.api.nvim_create_augroup("mini_files_load", { clear = true }),
      desc = "Load mini.files on a directory buffer",
      callback = function(args)
        if vim.fn.isdirectory(vim.api.nvim_buf_get_name(args.buf)) == 0 then return end
        require("lazy").load { plugins = { "mini.files" } }
        vim.api.nvim_exec_autocmds("BufEnter", { group = "MiniFiles", buffer = args.buf })
        return true
      end,
    })
  end,
  config = function() require("config.mini_files").setup() end,
}
