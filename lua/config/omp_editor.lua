--- omp's external editor (Ctrl+G in omp, app.editor.external) is Neovim.
---
--- omp runs $VISUAL on a temp file holding its draft and reads the file back
--- once the editor exits 0. ~/.omp/agent/extensions/nvim-editor.ts points
--- $VISUAL at scripts/omp-editor in this config, which picks the Neovim:
---
---   * omp in a Neovim :terminal: that Neovim ($NVIM);
---   * under tmux: a Neovim in the omp pane's window, else elsewhere in its
---     session, found by the pane option @nvim-server that `setup` publishes;
---   * under tmux with none running: a new Neovim in a pane split off omp's;
---   * otherwise plain `nvim FILE` in omp's terminal.
---
--- An existing Neovim opens the draft as a new buffer in a tab of its own
--- (`open`, called over RPC). The script waits on a marker file next to the
--- draft, which `track` removes once no window shows the draft any more
--- (`:wq`, `:q`, `:bd`), or on Neovim's socket going away. The draft buffer
--- is bufhidden=wipe, so it never lands in a session.
--- @module config.omp_editor

local M = {}

--- Watch `buf`, omp's draft, and remove `marker` once it is done.
--- @param marker string
--- @param buf? integer default: the current buffer
function M.track(marker, buf)
  buf = buf or vim.api.nvim_get_current_buf()
  vim.bo[buf].bufhidden = "wipe"
  vim.api.nvim_create_autocmd({ "BufWipeout", "BufDelete", "BufUnload" }, {
    buffer = buf,
    once = true,
    desc = "Tell omp's editor script the draft is done",
    callback = function() os.remove(marker) end,
  })
end

--- Open omp's draft `file` in a new tab and track it (scripts/omp-editor
--- calls this over RPC).
--- @param file string
--- @param marker string
function M.open(file, marker)
  vim.cmd.tabedit(vim.fn.fnameescape(file))
  M.track(marker)
end

--- Publish this Neovim's RPC address on its tmux pane (@nvim-server), so
--- scripts/omp-editor can find it, and withdraw it on exit.
function M.setup()
  local pane = vim.env.TMUX_PANE
  if not pane or (vim.env.TMUX or "") == "" then return end
  vim.system { "tmux", "set-option", "-p", "-t", pane, "@nvim-server", vim.v.servername }
  vim.api.nvim_create_autocmd("VimLeavePre", {
    group = vim.api.nvim_create_augroup("config_omp_editor", { clear = true }),
    desc = "Withdraw @nvim-server from this tmux pane",
    callback = function() vim.system({ "tmux", "set-option", "-pu", "-t", pane, "@nvim-server" }):wait() end,
  })
end

return M
