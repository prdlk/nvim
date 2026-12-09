--- omp's external editor (Ctrl+E in omp, app.editor.external in
--- ~/.omp/agent/keybindings.yml) is Neovim.
---
--- omp runs $VISUAL on a temp file holding its draft and reads the file back
--- once the editor exits 0. ~/.omp/agent/extensions/external-editor.ts points
--- $VISUAL at scripts/omp-editor in this config, which picks the Neovim:
---
---   * omp in a Neovim :terminal: that Neovim ($NVIM);
---   * under tmux: a Neovim in the omp pane's window, else elsewhere in its
---     session, found by the pane option @nvim-server that `setup` publishes;
---   * under tmux with none running: a new Neovim in a pane right of omp's (50%);
---   * otherwise plain `nvim FILE` in omp's terminal.
---
--- An existing Neovim opens the draft as a new buffer in a tab of its own
--- (`open`, called over RPC). The script waits on a marker file next to the
--- draft, which `track` removes once no window shows the draft any more
--- (`:wq`, `:q`, `:bd`), or on Neovim's socket going away. The draft buffer
--- is bufhidden=wipe, so it never lands in a session.
---
--- Each draft remembers the omp session's cwd (`cwd`): the rooter keeps
--- Neovim's cwd there rather than moving it to the temp directory, and the
--- prompt optimizer (config.omp_optimize) runs in that project.
--- @module config.omp_editor

local M = {}

local pending = {} ---@type table<string, string> draft path -> omp's cwd, until its buffer exists

local function key(path) return vim.uv.fs_realpath(path) or vim.fs.normalize(path) end

--- The omp session's cwd for draft buffer `buf`, or nil for any other buffer.
--- @param buf integer
--- @return string?
function M.cwd(buf)
  if buf == 0 then buf = vim.api.nvim_get_current_buf() end
  local name = vim.api.nvim_buf_get_name(buf)
  return vim.b[buf].omp_cwd or (name ~= "" and pending[key(name)] or nil)
end

--- Watch `buf`, omp's draft, and remove `marker` once it is done.
--- @param marker string
--- @param buf? integer default: the current buffer
--- @param cwd? string the omp session's cwd
function M.track(marker, buf, cwd)
  buf = buf or vim.api.nvim_get_current_buf()
  vim.bo[buf].bufhidden = "wipe"
  if cwd and cwd ~= "" then vim.b[buf].omp_cwd = cwd end
  pending[key(vim.api.nvim_buf_get_name(buf))] = nil
  vim.api.nvim_create_autocmd({ "BufWipeout", "BufDelete", "BufUnload" }, {
    buffer = buf,
    once = true,
    desc = "Tell omp's editor script the draft is done",
    callback = function() os.remove(marker) end,
  })
end

--- Open omp's draft `file` in a new tab and track it (scripts/omp-editor
--- calls this over RPC). `cwd` is registered first: the rooter runs on the
--- tab's BufEnter, before the buffer variable can be set.
--- @param file string
--- @param marker string
--- @param cwd? string the omp session's cwd
function M.open(file, marker, cwd)
  if cwd and cwd ~= "" then pending[key(file)] = cwd end
  vim.cmd.tabedit(vim.fn.fnameescape(file))
  M.track(marker, nil, cwd)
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
