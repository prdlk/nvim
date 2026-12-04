--- Full-screen TUIs (lazygit <C-g><C-g>, lazydocker <C-d><C-d>) and pj's
--- project tasks palette (<CR> / <C-m>).
---
--- The TUIs are tmux windows (tabs) of their own, opened right after
--- Neovim's, in its cwd; no terminal plugin inside Neovim. Pressing the key
--- again selects the running one instead of starting a second. Quitting the
--- TUI closes its window and tmux goes back to the last window, Neovim's.
--- On its way out the window runs `checktime` in this Neovim over its RPC
--- server (v:servername), so buffers the TUI changed (checkout, stash,
--- discard) are re-read; tmux's focus event alone does not reach Neovim
--- without a client attached. They need tmux.
local M = {}

local function warn(msg) vim.notify(msg, vim.log.levels.WARN, { title = "tmux" }) end

local function tmux() return require("config.pane_nav").env() == "tmux" end

--- @param args string[]
--- @return string|nil stdout, nil on failure (warned about)
local function run(args)
  local res = vim.system(vim.list_extend({ "tmux" }, args), { text = true }):wait()
  if res.code == 0 then return res.stdout end
  warn(("tmux %s: %s"):format(args[1], vim.trim(res.stderr or "")))
end

--- Select the tmux window running `cmd` for Neovim's cwd, or open one right
--- after Neovim's window. Windows are tagged with the window option
--- @nvim-tui = `cmd:cwd`, set in the same command list as new-window: the
--- TUI's own cwd is no key (lazygit moves to the repository root).
--- @param cmd string
local function window(cmd)
  if not tmux() then return warn(cmd .. " opens in a tmux window: start nvim inside tmux") end
  local pane, key = vim.env.TMUX_PANE, cmd .. ":" .. vim.fn.getcwd()
  local out = run { "list-windows", "-t", pane, "-F", "#{window_id}\t#{@nvim-tui}" }
  if not out then return end
  for line in out:gmatch "[^\n]+" do
    local id, tag = line:match "^(%S+)\t(.*)$"
    if tag == key then return run { "select-window", "-t", id } end
  end
  -- new-window takes a window, not a pane, as its target
  local win = run { "display-message", "-p", "-t", pane, "#{window_id}" }
  if not win then return end
  -- the window's command runs in tmux's default-shell (sh -c)
  local shell = ("%s; nvim --clean --server %s --remote-expr 'execute(\"checktime\")' >/dev/null"):format(
    cmd,
    vim.fn.shellescape(vim.v.servername)
  )
  local new = { "new-window", "-a", "-t", vim.trim(win), "-c", vim.fn.getcwd(), shell }
  run(vim.list_extend(new, { ";", "set-option", "-w", "@nvim-tui", key }))
end

function M.lazygit() window "lazygit" end

function M.lazydocker() window "lazydocker" end

local PALETTE = vim.fs.normalize "~/.config/tmux/plugins/tmux-palette-plugin/bin/tmux-palette.sh"

--- Expr mapping for normal-mode <CR> / <C-m>: pj's project tasks palette,
--- tmux.conf's prefix + t. pj-palette reads the project from the active
--- pane's cwd, which is Neovim's. Plain <CR> wherever it already means
--- something or the palette cannot run: special buffers (quickfix jumps,
--- the command-line window), a count (`3<CR>`), outside tmux.
--- @return string
function M.tasks()
  if
    not tmux()
    or vim.bo.buftype ~= ""
    or vim.fn.getcmdwintype() ~= ""
    or vim.v.count > 0
    or vim.fn.executable(PALETTE) == 0
  then
    return "<CR>"
  end
  vim.schedule(function()
    vim.system({ PALETTE, "tasks" }, { text = true }, function(result)
      if result.code == 0 then return end
      vim.schedule(
        function() vim.notify("pj tasks palette: " .. vim.trim(result.stderr or ""), vim.log.levels.WARN) end
      )
    end)
  end)
  return ""
end

return M
