--- mini.files, the file tree: floating Miller columns over the editor,
--- opened on <C-e> at the current file (plugins/mini-files.lua). It carries
--- the keys of the Neo-tree sidebar it replaces on top of mini.files' own
--- (h/H/L, m/' bookmarks, = to apply buffer edits, g? help). Opening a file
--- closes the tree, whichever way it is opened (l, <CR>, visual l, ...):
---
---   l / <CR> go in / open             S / <S-CR>, s, t: split, vsplit, tab
---   a    new file, `dir/` = directory A  new directory   (both close the tree)
---   . / <BS> show / hide ignored      f / <C-x>  filter files / clear filter
---   R    re-read the disk             P  toggle preview
---   O    open with the system         Y  copy path / name to the clipboard
---   N    yazi in a kitty window       <Leader>p  image (kitten icat)
---   <C-a><C-a> mention in omp         q / Q / <C-q> / <C-e> / ?  close / help
---
--- Delete, rename, copy and move stay mini.files' text edits (dd, cw, yy/p,
--- dd/p, then =), which also tell LSP servers about renames.
---
--- Hidden like the sidebar hid them: config.ignore_patterns' never-show lists
--- always; its `patterns`, the repository's .rgignore and git-ignored paths
--- until `.` / <BS> shows them.
--- @module config.mini_files

local ignore = require "config.ignore_patterns"

local M = {}

local never_shown =
  ignore.name_matcher(vim.list_extend(vim.list_extend({}, ignore.never_show), ignore.never_show_patterns))
local hidden = ignore.name_matcher(ignore.patterns)
local show_hidden = false
local file_filter ---@type string? lower-cased `f` filter, matched in file names
local preview = false

local rg_raw, rg_match ---@type string[]?, fun(name: string): boolean
--- @param dir string
--- @param name string
local function rgignored(dir, name)
  local raw = ignore.read_rgignore(dir)
  if raw ~= rg_raw then
    rg_raw, rg_match = raw, ignore.name_matcher(raw)
  end
  return rg_match(name)
end

--- mini.files `content.filter`
--- @param entry { name: string, path: string, fs_type: string }
function M.filter(entry)
  if never_shown(entry.name) then return false end
  if file_filter and entry.fs_type == "file" and not entry.name:lower():find(file_filter, 1, true) then return false end
  return show_hidden or not (hidden(entry.name) or rgignored(vim.fs.dirname(entry.path), entry.name))
end

--- mini.files `content.sort`: gets one directory's entries at a time, so
--- git-ignored ones are dropped here with one `git check-ignore` per
--- directory (tracked files are never reported ignored).
--- @param entries { name: string, path: string, fs_type: string }[]
function M.sort(entries)
  if not show_hidden and #entries > 0 then
    local names = vim.tbl_map(function(entry) return entry.name end, entries)
    local res = vim
      .system({ "git", "-C", vim.fs.dirname(entries[1].path), "check-ignore", "-z", "--stdin" }, {
        stdin = table.concat(names, "\0"),
      })
      :wait()
    -- exit 1: nothing ignored; 128: not in a repository
    if res.code == 0 then
      local ignored = {}
      for name in res.stdout:gmatch "[^%z]+" do
        ignored[name] = true
      end
      entries = vim.tbl_filter(function(entry) return not ignored[entry.name] end, entries)
    end
  end
  return require("mini.files").default_sort(entries)
end

--- Re-read every shown directory (mini.files asks first about unapplied
--- edits).
local function reread() require("mini.files").refresh { content = { filter = M.filter } } end

--- Toggle the tree: open it on the current file (the columns from the cwd
--- down to it, as the sidebar showed it), else on the cwd.
function M.toggle()
  local files = require "mini.files"
  -- false: the user kept unapplied edits open
  if files.close() ~= nil then return end
  local name = vim.api.nvim_buf_get_name(0)
  files.open(vim.bo.buftype == "" and vim.uv.fs_stat(name) and name or vim.fn.getcwd())
  files.reveal_cwd()
end

--- @return { name: string, path: string, fs_type: string }?
local function entry() return require("mini.files").get_fs_entry() end

--- The directory `a` / `A` create in: the directory under the cursor, a
--- file's own directory, else (blank or new line) the focused column's.
--- @return string
local function target_dir()
  local cur = entry()
  if cur then return cur.fs_type == "directory" and cur.path or vim.fs.dirname(cur.path) end
  local state = require("mini.files").get_explorer_state()
  return state.branch[state.depth_focus]
end

--- `a` / `A`: prompt for a name (nested `a/b.lua` allowed), create it, close
--- the tree and, for a file, edit it in the window the tree opened from.
--- @param dir_only boolean
local function add(dir_only)
  return function()
    local dir = target_dir()
    local shown = vim.fn.fnamemodify(dir, ":~:.")
    shown = (shown == "" or shown == ".") and "./" or shown:gsub("/?$", "/")
    local prompt = dir_only and ("New directory in %s: "):format(shown)
      or ("New file in %s (directories end with /): "):format(shown)
    vim.ui.input({ prompt = prompt }, function(name)
      name = vim.trim(name or "")
      if name == "" then return end
      local is_dir = dir_only or name:sub(-1) == "/"
      local path = vim.fs.normalize(vim.fs.joinpath(dir, name))
      if vim.uv.fs_stat(path) then
        return vim.notify(("Already exists: %s"):format(vim.fn.fnamemodify(path, ":~:.")), vim.log.levels.WARN)
      end
      local ok, err = pcall(function()
        vim.fn.mkdir(is_dir and path or vim.fs.dirname(path), "p")
        if not is_dir and vim.fn.writefile({}, path) ~= 0 then error("cannot write " .. path, 0) end
      end)
      if not ok then return vim.notify(tostring(err), vim.log.levels.ERROR) end
      -- false: the user kept unapplied edits open; nil: already closed
      if require("mini.files").close() == false then return end
      if not is_dir then vim.cmd.edit(vim.fn.fnameescape(path)) end
    end)
  end
end

--- Open the file under the cursor with `cmd` in the window the tree opened
--- from, closing the tree; a directory is entered instead.
--- @param cmd string
local function open_with(cmd)
  return function()
    local files, cur = require "mini.files", entry()
    if not cur then return end
    if cur.fs_type ~= "file" then return files.go_in() end
    if files.close() ~= false then vim.cmd(cmd .. " " .. vim.fn.fnameescape(cur.path)) end
  end
end

--- Y: pick a form of the entry's path to copy to the clipboard
local function copy_selector()
  local cur = entry()
  if not cur then return end
  local path, name, modify = cur.path, cur.name, vim.fn.fnamemodify
  local vals = {
    ["BASENAME"] = modify(name, ":r"),
    ["EXTENSION"] = modify(name, ":e"),
    ["FILENAME"] = name,
    ["PATH (CWD)"] = modify(path, ":."),
    ["PATH (HOME)"] = modify(path, ":~"),
    ["PATH"] = path,
    ["URI"] = vim.uri_from_fname(path),
  }
  local options = vim.tbl_filter(function(val) return vals[val] ~= "" end, vim.tbl_keys(vals))
  table.sort(options)
  vim.ui.select(options, {
    prompt = "Choose to copy to clipboard:",
    format_item = function(item) return ("%s: %s"):format(item, vals[item]) end,
  }, function(choice)
    if not vals[choice] then return end
    vim.notify(("Copied: `%s`"):format(vals[choice]))
    vim.fn.setreg("+", vals[choice])
  end)
end

--- <C-a><C-a>: the entries of lines `first`..`last` as `@path` mentions in
--- omp's input (config.omp_term)
--- @param first integer
--- @param last integer
local function send_to_omp(first, last)
  local files, paths = require "mini.files", {}
  for line = math.min(first, last), math.max(first, last) do
    local cur = files.get_fs_entry(0, line)
    if cur then paths[#paths + 1] = cur.path end
  end
  require("config.omp_term").send_paths(paths)
end

--- @param buf integer
local function map_keys(buf)
  local files = require "mini.files"
  local function map(mode, lhs, rhs, desc) vim.keymap.set(mode, lhs, rhs, { buffer = buf, desc = desc, nowait = true }) end

  local function go_in()
    for _ = 1, vim.v.count1 do
      files.go_in { close_on_file = true }
    end
  end
  map("n", "l", go_in, "Go in (a file opens and closes the tree)")
  map("n", "<CR>", go_in, "Go in (a file opens and closes the tree)")
  map("n", "S", open_with "split", "Open in a split")
  map("n", "<S-CR>", open_with "split", "Open in a split")
  map("n", "s", open_with "vsplit", "Open in a vertical split")
  map("n", "t", open_with "tab drop", "Open in a tab")
  map("n", "a", add(false), "New file (dir/ = directory), then close")
  map("n", "A", add(true), "New directory, then close")
  local function toggle_hidden()
    show_hidden = not show_hidden
    reread()
  end
  map("n", ".", toggle_hidden, "Show/hide ignored entries")
  map("n", "<BS>", toggle_hidden, "Show/hide ignored entries")
  map("n", "f", function()
    vim.ui.input({ prompt = "Filter files: ", default = file_filter }, function(text)
      if text == nil then return end
      text = vim.trim(text)
      file_filter = text ~= "" and text:lower() or nil
      reread()
    end)
  end, "Filter file names")
  map("n", "<C-x>", function()
    file_filter = nil
    reread()
  end, "Clear the file filter")
  map("n", "R", reread, "Re-read the disk")
  map("n", "P", function()
    preview = not preview
    files.refresh { windows = { preview = preview } }
  end, "Toggle preview")
  map("n", "O", function()
    local cur = entry()
    if cur then vim.ui.open(cur.path) end
  end, "Open with the system")
  map("n", "Y", copy_selector, "Copy path to the clipboard")
  map("n", "N", function()
    local cur = entry()
    if not cur then return end
    local dir = cur.fs_type == "directory" and cur.path or vim.fs.dirname(cur.path)
    vim.fn.jobstart { "kitty", "--detach", "--directory", dir, "yazi" }
  end, "yazi in a kitty window")
  map("n", "<Leader>p", function()
    local cur = entry()
    if not (cur and cur.fs_type == "file") then return vim.notify("Not a file", vim.log.levels.WARN) end
    if files.close() ~= false then
      require("snacks").terminal({ "kitten", "icat", "--hold", cur.path }, { interactive = true, auto_close = false })
    end
  end, "Show the image (kitten icat)")
  map("n", "<C-a><C-a>", function()
    local line = vim.fn.line "."
    send_to_omp(line, line)
  end, "Mention in omp")
  map("x", "<C-a><C-a>", function()
    local first, last = vim.fn.line "v", vim.fn.line "."
    vim.api.nvim_feedkeys(vim.keycode "<Esc>", "nx", false)
    send_to_omp(first, last)
  end, "Mention the selection in omp")
  for _, lhs in ipairs { "Q", "<C-q>" } do
    map("n", lhs, files.close, "Close the tree")
  end
  map("n", "?", files.show_help, "Show help")
end

function M.setup()
  require("mini.files").setup {
    content = { filter = M.filter, sort = M.sort },
    -- <BS> toggles hidden entries, as in the sidebar; R re-reads instead
    mappings = { reset = "" },
  }
  local group = vim.api.nvim_create_augroup("config_mini_files", { clear = true })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "MiniFilesBufferCreate",
    desc = "Neo-tree sidebar keys in mini.files",
    callback = function(args) map_keys(args.data.buf_id) end,
  })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "MiniFilesExplorerClose",
    desc = "Drop the mini.files file filter and preview",
    callback = function()
      file_filter, preview = nil, false
    end,
  })
  -- l / <CR> close on a file themselves (also when the file is already
  -- shown, where no BufWinEnter fires); this catches the rest, such as
  -- visual l opening several files
  vim.api.nvim_create_autocmd("BufWinEnter", {
    group = group,
    desc = "Close mini.files once it opened a file",
    callback = function(args)
      if vim.bo[args.buf].buftype ~= "" then return end
      local files = require "mini.files"
      if files.get_explorer_state() then vim.schedule(files.close) end
    end,
  })
end

return M
