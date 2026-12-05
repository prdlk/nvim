--- Optimize the prompt in the current buffer with omp's `prompt-optimizer`
--- subagent (~/.omp/agent/agents/prompt-optimizer.md). The run is
--- asynchronous: Neovim stays usable.
---
--- <C-a><C-o> is mapped buffer-locally on omp's drafts (`omp-editor-*.md`,
--- the files omp's Ctrl+E editor opens here, see config.omp_editor); the
--- :OmpOptimize [notes] and :OmpOptimizeCancel commands work on any buffer.
--- A draft runs in the omp session's own cwd, so the subagent sees that
--- project's skills, agents and MCP config. The optimized text replaces the
--- buffer as one undo step (`u` restores the original); `:wq` then hands it
--- back to omp.
---
--- Why the buffer text goes to a file and not into the prompt argument:
--- omp scans prompt text for magic keywords, /skill:<name> tokens and @path
--- mentions. Text passed inline would trigger them in the headless session.
--- @module config.omp_optimize

local M = {}

M.config = {
  cmd = "omp",
  agent = "prompt-optimizer",
  max_time = "5m", -- --max-time: omp stops the run and exits 1
  -- --max-cost in USD: omp exits 3. Set to false to disable. A relay on the
  -- default model (opus) spent $1.87 on its first turn, so $1 always failed;
  -- runs with the smol relay finish well under $5.
  max_cost = 5,
  thinking = "low", -- main session only relays. The agent file sets its own level.
  -- main session model: the `smol` role, since it only hands the job to the
  -- subagent, whose agent file pins the model that rewrites (@slow)
  model = "smol",
  extra_args = {}, -- more launch flags, for example { "--profile", "work" }
  apply = "replace", -- "replace" the buffer, or open the result in a "split"
  keymap = "<C-a><C-o>", -- buffer-local on files matching `pattern`; false for none
  pattern = "omp-editor-*.md", -- omp's external-editor drafts
}

local EXIT = {
  [1] = "run failed (model error, abort, or --max-time)",
  [2] = "usage error (bad flag or value)",
  [3] = "stopped at the --max-cost limit",
  [129] = "terminated (SIGHUP)",
  [130] = "terminated (SIGINT)",
  [143] = "cancelled",
}

local running = {} -- bufnr -> vim.SystemObj

local function notify(msg, level) vim.notify(msg, level or vim.log.levels.INFO, { title = "omp optimize" }) end

--- The omp session's cwd for its drafts, else the buffer's repository, else
--- its directory.
local function project_root(buf)
  local omp_cwd = require("config.omp_editor").cwd(buf)
  if omp_cwd then return omp_cwd end
  local name = vim.api.nvim_buf_get_name(buf)
  if name == "" then return vim.uv.cwd() end
  return vim.fs.root(buf, ".git") or vim.fs.dirname(name)
end

local function build_prompt(cfg, input, output, source, notes)
  local lines = {
    ("Use the %s subagent for this job. Do not do the work yourself. Do not start a different agent."):format(cfg.agent),
    "",
    "Give the subagent this assignment without changes:",
    -- Backticks: omp ignores magic keywords in inline code, so a path segment
    -- such as "orchestrate" cannot trigger one.
    ("- Input file: `%s`"):format(input),
    ("- Output file: `%s`"):format(output),
    ("- Source path: %s"):format(source ~= "" and ("`" .. source .. "`") or "none"),
  }
  if notes and notes ~= "" then lines[#lines + 1] = "- Author notes: " .. notes end
  lines[#lines + 1] = ""
  lines[#lines + 1] = "When the subagent is done, reply with its final report, word for word, and no other text."
  return table.concat(lines, "\n")
end

local function show_in_split(lines)
  -- stacked: Neovim's pane is too narrow for side-by-side windows
  vim.cmd "new"
  local buf = vim.api.nvim_get_current_buf()
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].buftype = "nofile"
  vim.bo[buf].bufhidden = "wipe"
  vim.bo[buf].filetype = "markdown"
end

--- Start a background run for the current buffer.
---@param opts? { notes?: string }
function M.run(opts)
  opts = opts or {}
  local cfg = M.config
  local buf = vim.api.nvim_get_current_buf()

  if running[buf] then
    return notify("A run is in progress for this buffer. Use :OmpOptimizeCancel to stop it.", vim.log.levels.WARN)
  end
  if vim.fn.executable(cfg.cmd) ~= 1 then
    return notify(("`%s` is not on $PATH"):format(cfg.cmd), vim.log.levels.ERROR)
  end

  local original = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  if vim.trim(table.concat(original, "\n")) == "" then return notify("The buffer is empty.", vim.log.levels.WARN) end

  -- A snapshot of the buffer, unsaved changes included, in a private directory.
  local dir = vim.fn.tempname()
  vim.fn.mkdir(dir, "p")
  local input, output = dir .. "/prompt.in.md", dir .. "/prompt.out.md"
  vim.fn.writefile(original, input)

  local tick = vim.api.nvim_buf_get_changedtick(buf)
  local root = project_root(buf)

  local cmd = {
    cfg.cmd,
    "-p", -- print mode: no UI, final answer on stdout
    "--no-session", -- do not save this run in session history
    "--no-title", -- no title-generation request
    "--wait-async", -- wait for the subagent result before exit
    "--cwd",
    root, -- project skills, agents and MCP config resolve from here
    "--add-dir",
    dir, -- make the temp directory a workspace directory
    "--max-time",
    cfg.max_time,
  }
  if cfg.max_cost then vim.list_extend(cmd, { "--max-cost", tostring(cfg.max_cost) }) end
  if cfg.thinking then vim.list_extend(cmd, { "--thinking", cfg.thinking }) end
  if cfg.model then vim.list_extend(cmd, { "--model", cfg.model }) end
  vim.list_extend(cmd, cfg.extra_args)
  -- `--` ends flag parsing: all text after it is the message.
  vim.list_extend(cmd, { "--", build_prompt(cfg, input, output, vim.api.nvim_buf_get_name(buf), opts.notes) })

  local function finish(res)
    running[buf] = nil
    local ok, result = pcall(vim.fn.readfile, output)
    vim.fn.delete(dir, "rf")

    local report = vim.trim(res.stdout or "")
    if res.code ~= 0 or not ok or #result == 0 then
      local reason = EXIT[res.code] or ("exit " .. res.code)
      if res.code == 0 then reason = "the subagent wrote no output file" end
      local detail = vim.trim((res.stderr or "") .. "\n" .. report)
      return notify(("Failed: %s\n%s"):format(reason, detail), vim.log.levels.ERROR)
    end

    if table.concat(result, "\n") == table.concat(original, "\n") then
      return notify(report ~= "" and report or "UNCHANGED")
    end
    if not vim.api.nvim_buf_is_valid(buf) then
      return notify("The buffer was closed. The result was discarded.", vim.log.levels.WARN)
    end

    local untouched = vim.api.nvim_buf_get_changedtick(buf) == tick
    if cfg.apply == "replace" and untouched and vim.bo[buf].modifiable then
      -- One undo step: `u` restores the original prompt.
      vim.api.nvim_buf_set_lines(buf, 0, -1, false, result)
    else
      -- The buffer changed during the run (or apply = "split"): do not overwrite it.
      show_in_split(result)
      if cfg.apply == "replace" then
        report = report .. "\nThe buffer changed during the run. The result is in a split."
      end
    end
    notify(report ~= "" and report or "OPTIMIZED")
  end

  -- stdin is not piped, so omp cannot wait on an open stdin.
  running[buf] = vim.system(cmd, { text = true, cwd = root }, vim.schedule_wrap(finish))
  notify "Run started. The buffer is updated when the run is complete."
end

--- Stop the run for the current buffer.
function M.cancel()
  local job = running[vim.api.nvim_get_current_buf()]
  if not job then return notify("No run is in progress for this buffer.", vim.log.levels.WARN) end
  job:kill(15) -- SIGTERM: omp exits 143
end

---@param opts? table Overrides for M.config
function M.setup(opts)
  M.config = vim.tbl_deep_extend("force", M.config, opts or {})

  vim.api.nvim_create_user_command(
    "OmpOptimize",
    function(c) M.run { notes = c.args } end,
    { nargs = "*", desc = "Optimize the prompt in this buffer with omp" }
  )
  vim.api.nvim_create_user_command("OmpOptimizeCancel", M.cancel, { desc = "Stop the omp prompt optimizer" })

  if M.config.keymap then
    vim.api.nvim_create_autocmd({ "BufRead", "BufNewFile" }, {
      group = vim.api.nvim_create_augroup("config_omp_optimize", { clear = true }),
      pattern = M.config.pattern,
      desc = "Map the omp prompt optimizer on omp's drafts",
      callback = function(ev)
        vim.keymap.set("n", M.config.keymap, function() M.run() end, {
          buffer = ev.buf,
          desc = "omp: optimize prompt in buffer",
        })
      end,
    })
  end
end

return M
