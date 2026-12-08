# prdlk/nvim

Personal Neovim config built on [AstroNvim](https://github.com/AstroNvim/AstroNvim) v6 (`version = "^6"` in `lua/lazy_setup.lua`), targeting Neovim 0.12.

It started from the AstroNvim template and now adds git-aware sessions, `fff`-backed file search, multiplexer-aware split navigation, mermaid diagnostics, MDX templates, and an Oh My Pi side terminal. One plugin per job: where AstroNvim or a community pack ships a second implementation of something already covered, it is disabled rather than configured.

## Requirements

| Tool | Used by |
| --- | --- |
| Neovim 0.12+, git | everything |
| Nerd Font | icons (`icons_enabled = true`) |
| `fd`, `ripgrep` | `<C-f>e` / `<C-f>m` pickers, grug-far |
| `cargo` (fallback only) | `fff` builds from source when no prebuilt binary downloads |
| `node` + `npm` | mermaid validator (installs `mermaid` + `jsdom` under `stdpath("data")` on first use) |
| `lazygit`, `lazydocker`, `gh` (+ `gh-dash`), `ghq` | git/GitHub/project binds |
| `kitty`, `yazi` | yazi launchers |
| `omp` + `omp plugin install omp.nvim` | Oh My Pi terminal; live active-file context (`omp.nvim`) |
| `uv` / a project venv | ty third-party imports (`uv sync`) |

Language servers, formatters, and linters come from the AstroCommunity packs through Mason.

## Installation

Back up any existing config:

```shell
mv ~/.config/nvim ~/.config/nvim.bak
mv ~/.local/share/nvim ~/.local/share/nvim.bak
mv ~/.local/state/nvim ~/.local/state/nvim.bak
mv ~/.cache/nvim ~/.cache/nvim.bak
```

Clone and start:

```shell
git clone https://github.com/prdlk/nvim ~/.config/nvim
nvim
```

`init.lua` bootstraps lazy.nvim on first launch and installs the plugins pinned in `lazy-lock.json`.

## Layout

```
init.lua               lazy.nvim bootstrap, terminal title, cursor shape
lua/lazy_setup.lua     AstroNvim import, leader keys (<Space>, localleader ","), lazy options
lua/community.lua      AstroCommunity imports (language packs, colorscheme, trouble)
lua/plugins/           plugin specs and AstroNvim overrides, one file per concern
lua/config/            plain Lua modules used by the plugin specs
lua/polish.lua         runs last; registers the <Leader>u toggles
templates/mdx/         template.nvim snippets for MDX docs
scripts/               mermaid-validator.mjs (node process used by config/mermaid.lua), omp-editor (omp's $VISUAL)
```

## What's included

**Languages** (`lua/community.lua`): Go (+ golangci-lint), Rust, TypeScript, Biome, Python (ty, ruff), HTML/CSS, Tailwind, JSON, YAML, TOML, Proto, Pkl, MDX.

**Python** (`plugins/python.lua`): Astral's tools only. [ruff](https://docs.astral.sh/ruff/) lints, sorts imports and formats. [ty](https://github.com/astral-sh/ty) is the language server (types, completion, hover, navigation), which ruff doesn't do. Ruff's hover and ty's syntax errors are off, so each appears once. Ruff's rules are its defaults (pyflakes `F`, which covers unused imports and variables and undefined names, plus pycodestyle `E4`/`E7`/`E9`) extended with `I`, `B`, `UP`, `SIM`, `C4` and `RUF`. They are set in ruff's LSP settings, not a ruff.toml. A project's own `[tool.ruff]` or `ruff.toml` still wins (`configurationPreference = "filesystemFirst"`). ty and ruff find the environment themselves: `$VIRTUAL_ENV`, an active Conda/Pixi env, `.venv` in the project root, then `python3` on PATH. A project whose venv lives elsewhere sets `[tool.ty.environment] python`; venv-selector is turned off. On save the code action pass applies ruff's fixes and import sorting, then conform runs `ruff_organize_imports` and `ruff_format`.

**Format on save** (`plugins/conform.lua`, `config/lsp_code_actions.lua`): on save, `source.organizeImports` and `source.fixAll` code actions run first, then conform formats. JavaScript buffers get the code actions but are not formatted. `<Leader>uf` turns the whole pipeline on or off.

**Working directory** (`rooter` in `plugins/astrocore.lua`): nvim's global cwd follows the current buffer. It moves to the buffer's project root (its language server's root, else the nearest `.git`, else a `package.json` / `lua` / `Cargo.toml` / `Pipfile` / `docs.json` marker), or to the buffer's own directory outside any project.

**Sessions** (`config/session.lua`): sessions are keyed by `<worktree root>@<branch>`, so each worktree and branch keeps its own layout. On `VimEnter`, the saved session is restored. With no saved session, the repository root's `README.md` opens (the cwd's outside a repository), and without one the snacks dashboard shows. None of this happens when nvim is started with file arguments. Sessions save on exit.

**Search**: `fff.nvim` handles files and grep (frecency, respects `.gitignore` and `.ignore`). snacks.picker handles everything else. `config/ignore_patterns.lua` holds the shared ignore list used by the snacks pickers and the mini.files tree. Grep (`plugins/fff.lua`) is tuned to find which file holds some content. It shows at most 5 matches per file, so a page spans many files, and matching definitions come first. `<S-Tab>` cycles plain → fuzzy → regex → definitions only. A filename in the query (`init.lua setup`, `src/main.rs foo`) limits the search to that file. `<C-q>` sends the results to quickfix.

**Pane navigation** (`config/pane_nav.lua`): `<C-h/j/k/l>` moves between Neovim splits first. At the outermost split, the move goes to herdr, tmux, or kitty, whichever is the nearest ancestor process. Under tmux the move goes through smart-splits.nvim, loaded at startup, which flags the pane `@pane-is-vim` for `tmux.conf`. There, `<C-Up/Down/Left/Right>` and `<M-h/j/k/l>` are smart-splits resize and cross into tmux panes at the edge. Elsewhere smart-splits stays unloaded and resize is plain `:resize` on `<C-Up/Down/Left/Right>`.

**Mermaid** (`config/mermaid.lua`): tree-sitter highlights ```` ```mermaid ```` fences in markdown/MDX and `.mmd` files. Diagnostics come from mermaid's own parser running in a node process, which exits after 5 idle minutes. Run `:MermaidCheck` to re-validate.

**Markdown**: `:Vellum` opens a live GitHub-style preview (prdlk fork, `mdx` branch). In markdown and MDX buffers, visual `<Leader>e…` applies formatting (see below).

**Table editor**: [mdtt.nvim](https://github.com/prdlk/mdtt.nvim) (`plugins/mdtt.lua`), a Lua port of [mdtt](https://github.com/szktkfm/mdtt) on snacks.nvim. In markdown and MDX buffers, `<C-i>t` (or `:Mdtt`) opens the pipe table under the cursor in a float laid over it; off a table, it picks one of the buffer's tables or a new one. `q` writes the table back as one undo step; `:q` discards it. It is a `dev = true` plugin: lazy loads `~/Code/github.com/prdlk/mdtt.nvim` (`dev.path` in `lua/lazy_setup.lua`) and clones it from GitHub where that checkout is missing.

**AI completion** (`config/minuet.lua`, [minuet-ai.nvim](https://github.com/milanglacier/minuet-ai.nvim)): ghost text while typing, kept quiet. A suggestion is requested only once you have typed something in this insert, and only with the cursor at the end of a line. It waits 1.2 s without typing (at most one request every 1.5 s), stays short (64 tokens, stopping at a blank line), and is hidden while blink's completion menu is open. `<M-]>` asks for one anywhere. Next-edit prediction runs only on request (`<C-a>e`). Both use the first reachable provider, in this order:

1. Inception: `mercury-coder` FIM; next edits on `mercury-3`.
2. Ollama: the local `inkling-2-mini`. This is what being offline lands on. Ghost text uses raw `/api/generate` because the model has no FIM and its chat template always reasons. Next edits use chat and are slow.
3. OpenCode Go: `deepseek-v4.1-flash`, sent with the `x-opencode-session` header Go requires.
4. OpenRouter: `deepseek/deepseek-v4.1-flash`; next edits on `google/gemini-3.1-flash-lite`.

Keys come from `INCEPTION_API_KEY`, `OPENCODE_GO_API_KEY` and `OPENROUTER_API_KEY` in the environment (fish `conf.d/secrets.fish`). A provider whose key is unset is skipped. The order is re-probed at startup and on `InsertEnter`/`FocusGained` at most once a minute, so going offline switches to Ollama by the next insert. A switch is announced in a notification. Ghost text never auto-triggers in Python, outside file buffers, or inside the LeetCode work directory. `<C-a><C-s>` turns both features off and on.

**AI**: `<C-a><C-a>` opens Oh My Pi (`config/omp_term.lua`). Under tmux it is a pane below nvim's, 33% of its height, and the bind reuses an omp pane before splitting a new one. It focuses one already in nvim's window, or moves one from another window of the session below nvim, preferring one in nvim's cwd. Detection walks the process tree, so wrapped omp panes shown as `python3` count. Nvim never kills it. A new omp runs as `omp --continue`: it resumes the latest omp session of nvim's cwd, or starts a fresh one if the directory has none. A new or joined pane takes 33% of nvim's height and is marked `@pane-fixed` in the same tmux command, so tmux's even-out hooks leave the split alone. In visual mode the bind also pastes `@path:first-last ` for the selected lines into omp's input (bracketed, so nothing is submitted) and focuses the pane, ready for the question; a fresh pane gets it once omp's TUI is up. The path is relative to omp's cwd when possible. A modified or unnamed buffer is snapshotted to a temp file first, so omp never reads stale disk content. Elsewhere `<C-a><C-a>` toggles a snacks terminal at the bottom, 33% of the editor tall, also running `omp --continue`; the visual send needs tmux.

**Live context** ([omp.nvim](https://github.com/rauls-kjarners/omp.nvim), `plugins/omp.lua`): every omp running in nvim's cwd follows the active file. Nvim sends `path:line`, or `path:first-last` for a visual selection, on buffer switches and cursor moves. It goes over the unix socket each omp opens in `$XDG_RUNTIME_DIR/omp-nvim-sockets`, matched by cwd. omp shows it above its input and attaches it to each prompt as a hidden note, so "this function" needs no path. It needs the omp half, installed with `omp plugin install omp.nvim`; an omp started before the install picks it up only after a restart.

**omp's editor** (`config/omp_editor.lua`, `scripts/omp-editor`): omp's external-editor key (`Ctrl+E` in `~/.omp/agent/keybindings.yml`; Alt+G for `local://` files) edits the draft in Neovim. The omp extension `~/.omp/agent/extensions/external-editor.ts` sets omp's `$VISUAL` to `scripts/omp-editor`; `$VISUAL` everywhere else stays plain nvim. The script picks the nvim:

1. Inside nvim's own terminal (`$NVIM`), that nvim.
2. Under tmux, a running nvim of the session, preferring one in omp's window. Each nvim publishes its RPC address as the tmux pane option `@nvim-server` at startup.
3. Under tmux with none running, a new nvim in a pane split above omp's, 67% of the height (omp keeps 33%). It listens on a known socket and stays the session's nvim if the draft is closed with `:bd` rather than `:wq`.
4. Elsewhere, plain `nvim` in omp's terminal.

A running nvim opens the draft as a new buffer in a tab of its own, and its tmux pane takes focus. The draft is done once no window shows it (`:wq`, `:q`, `:bd`). omp then reads it back and gets focus again. The draft buffer is `bufhidden=wipe`, so it never enters a saved session. The draft remembers the omp session's cwd: the rooter keeps nvim's cwd there instead of moving it to the temp directory.

**Prompt optimizer** (`config/omp_optimize.lua`): on a draft (`omp-editor-*.md`), `<C-a><C-o>` rewrites the prompt with omp's `prompt-optimizer` subagent (`~/.omp/agent/agents/prompt-optimizer.md`). The run is a headless `omp -p` in the draft's omp session cwd, so the subagent sees that project's skills, agents and MCP config. It takes about 20–30 s and nvim stays usable meanwhile. The result replaces the buffer as one undo step (`u` restores the original), and the subagent's report shows as a notification; `:wq` then hands the result to omp. If you edit the buffer during the run, the result opens in a split instead. `:OmpOptimize [notes]` does the same on any buffer, with optional notes for the subagent, and `:OmpOptimizeCancel` stops a run. The relay session runs on the `smol` model role, the subagent on `@slow`. Each run is capped at $5 and 5 minutes.

**omp-continue**: the fish function `omp-continue` (chezmoi: `dot_config/fish/functions/omp-continue.fish`) runs `nvim +OmpContinue`. It is the pick-up-where-you-left-off layout. nvim restores this worktree/branch session as on any start. `:OmpContinue` (`config/omp_term.lua`) then opens omp below nvim exactly as `<C-a><C-a>` does (reusing a running omp pane, else resuming the directory's latest session), and focus ends in omp. Outside tmux, the function starts a new tmux session for the layout.

**Terminal tools** (`config/tui.lua`): `<C-g><C-g>` and `<C-d><C-d>` open lazygit and lazydocker in a tmux window (tab) of their own, right after nvim's, in nvim's cwd; there is no terminal plugin in nvim for them. Pressing the key again selects the running window (tagged with the window option `@nvim-tui`) instead of starting another. Quitting the tool closes its window, tmux goes back to nvim's, and the focus event re-reads buffers it changed. Both need tmux; elsewhere they only warn. Normal-mode `<CR>` (`<C-m>` is the same key to Neovim) opens pj's project tasks palette, tmux's `prefix t`, for nvim's cwd. It stays plain `<CR>` in special buffers (quickfix, command-line window), with a count, and outside tmux.

**UI**: the colorscheme follows the desktop's light/dark mode (`config/theme.lua`). On a dark one it is cyberdream (muted variant); on a light one, such as Omarchy's Hazy Peak, it is [koda.nvim](https://github.com/oskarnurm/koda.nvim)'s `koda-light`, with its background set to the theme's `#cccccc` and its cursor line, line numbers and comments adjusted to match. On Omarchy the mode is read from the active theme's `colors.toml` before the first colorscheme loads. Elsewhere it comes from `'background'` as Neovim detects it. Any later change of `'background'` swaps the colorscheme, and Omarchy's `theme-set` hook pushes `set background=…` into every running nvim, so open editors follow a theme switch. Bufferline, smear-cursor (loaded at `VeryLazy`). No statusline (`laststatus = 0`); heirline stays for the winbar breadcrumbs. Snacks dashboard is disabled.

### Disabled on purpose

Core or community plugins turned off in `plugins/user.lua` because something else already owns the job:

| Plugin | Replaced by |
| --- | --- |
| `none-ls.nvim`, `mason-null-ls.nvim` | conform (`mason-null-ls` would auto-register every Mason tool as a second formatter/linter client) |
| `toggleterm.nvim` | kitty / snacks terminals |
| `neo-tree.nvim`, `nvim-lsp-file-operations` | mini.files (`<C-e>`, see [File tree](#file-tree-c-e)); it sends LSP file operations for its renames itself (`nvim-lsp-file-operations` only bridges a tree's renames to LSP) |
| `lsp_signature.nvim` (not imported) | astrolsp's built-in signature help (`features.signature_help = true`) |
| `refactoring.nvim`, `dev-tools.nvim` (not imported) | LSP code actions (`<C-a>a`) |
| `tv.nvim` (removed) | fff + snacks pickers |

Startup on a TTY is ~80 ms with 41 of 65 plugins loaded eagerly (`:Lazy profile`); the rest load on their command, key, filetype, or `User AstroFile`.

## Keymaps

Leader is `<Space>`; localleader is `,`. Prefixes: `<C-f>` find, `<C-g>` git/GitHub, `<C-b>` buffers, `<C-a>` assist, `<Leader>u` UI toggles.

### Files and search

| Key | Action |
| --- | --- |
| `<Leader><Leader>` | Find files with fff (cwd) |
| `<Leader>e` | Git files |
| `<C-f>f` / `<C-f>.` | Find files in cwd / in the buffer's directory |
| `<C-f>w` / `<C-f>z` / `<C-f><C-w>` | Live grep / fuzzy grep / grep word or selection |
| `<C-f>r` | Resume last find/grep |
| `<C-f>e` | Pick an extension, then find files with that extension |
| `<C-f>m` | Files modified today |
| `<C-f>x` | URLs in the buffer (opens in browser) |
| `<C-f>o` / `<C-f>p` / `<C-f>P` | Recent files / projects / ghq repos |
| `<Leader>fp` / `<S-Space><S-Space>` | Projects (includes `ghq list -p` repos when `ghq` is installed; `<S-Space>` needs kitty keyboard protocol) |
| `<C-f>d` / `<C-f>l` | Diagnostics / lines |
| `<C-f>gw` `gd` `gm` `gp` `gc` | Workflows, Devbox/Docker, Makefiles, package.json, `.ai/` files |
| `<C-f><C-f>` | LSP symbols |
| `<C-i><C-i>` | Template picker (`<C-i>` is a prefix, so it also takes over `<Tab>` in normal mode) |
| `<C-i>t` | Markdown/MDX: edit the table under the cursor, or pick one / create one |
| `<C-r>` | Find & replace (grug-far, in a full-width split along the bottom; linewise visual selection limits the range) |
| `<C-e>` | File tree (mini.files) at the current file; again to close |

File pickers open the selection with `:tab drop` on `<CR>` and in a horizontal split on `<S-CR>` (`<C-v>` still splits vertically): nvim's pane is too narrow for side-by-side windows.

### Editing and navigation

| Key | Action |
| --- | --- |
| `f` / `F` | Flash word-start labels / toggle fold |
| `g/` | Flash search: type a pattern, labels on every match |
| `s` / `S` | Flash jump / Flash treesitter |
| `J` / `K` | Next / previous diagnostic |
| `H` / `L` | Previous / next buffer |
| `]]` / `[[` | Next / previous LSP reference |
| `<C-h/j/k/l>` | Move between splits, then tmux/herdr/kitty panes |
| `<C-Up/Down/Left/Right>` | Resize split |
| `vv` / `T` | Select all / go to top |
| visual `D` / `R` | Delete / replace every occurrence of the selection |
| `<C-p>` | Paste from system clipboard |

### Buffers, windows, saving

| Key | Action |
| --- | --- |
| `<C-s>` | Save if modified, otherwise buffer picker |
| `<C-w>` | Save buffer |
| `<C-c>` | Save if modified, then close buffer |
| `<C-q>` | Close window; save all and quit if it's the last one |
| `ZZ` / `<A-q>` | Save all and quit |
| `<C-b>b` / `<C-b>f` / `<C-b><C-c>` | Pick buffer / find buffers / close all other buffers |

`<C-w>` is remapped to save, so the built-in window prefix is not available on it.

### Git and GitHub

| Key | Action |
| --- | --- |
| `<C-g><C-g>` | lazygit in its own tmux window |
| `<C-g><C-d>` | CodeDiff review workspace |
| `<C-g>d` / `<C-g><C-b>` | Git diff / branches picker |
| `<C-g><C-i>` / `<C-g>I` | GitHub issues (open / all) |
| `<C-g><C-p>` / `<C-g>P` | GitHub PRs (open / all) |
| `<C-g>o` | Open the repo on the web |
| `<C-d><C-d>` | lazydocker in its own tmux window |
| `<CR>` / `<C-m>` | pj project tasks palette (tmux only; plain `<CR>` in special buffers or with a count) |

### Assist

| Key | Action |
| --- | --- |
| `<C-a>a` | Code actions |
| `<C-a>s` / `<C-a>S` | Document / workspace symbols (`<C-t>` in the picker sends results to Trouble) |
| `<C-a>d` | Diagnostics (`<C-t>` sends results to Trouble) |
| `<C-a><C-s>` | Toggle AI completion (ghost text and next edits) |
| `<C-a>e` / `<C-a>x` | Predict / dismiss the next edit |
| `<C-l>` (normal) | Apply the next-edit preview while one shows, else move right a split |
| `<C-l>` / `<C-w>` / `<C-h>` (insert) | Accept the ghost text / accept its next word / dismiss it; each keeps its usual meaning when no ghost text shows |
| `<M-]>` / `<M-[>` (insert) | Next / previous ghost-text suggestion, or request one |
| `<C-a><C-a>` | Oh My Pi (tmux pane right / toggled snacks terminal); visual: send the selected lines to it |
| `<C-a><C-o>` | omp drafts (`omp-editor-*.md`): optimize the prompt with omp's `prompt-optimizer` subagent |

LSP binds are created only when the attached server supports the method (`plugins/astrolsp.lua`).

### Markdown (visual mode, markdown/MDX buffers)

`<Leader>ei` italic, `eb` bold, `ec` inline code, `ex` link, `el` / `eL` unordered / ordered list, `eC` code block.

### Table editor (`<C-i>t`)

mdtt's keys (`hjkl`, `i` / `I`, `o` / `vo`, `dd` / `vd`, `yy` / `vy` / `y.`, `p`, `x`, `?`, `q`); the full table is in the [mdtt.nvim README](https://github.com/prdlk/mdtt.nvim#keys).

### File tree (`<C-e>`)

mini.files (`config/mini_files.lua`) in floating columns from the cwd down to the current file; `nvim <dir>` and `:e <dir>` open it too. It hides what the old Neo-tree sidebar hid: `config/ignore_patterns.lua`'s never-show lists always, its `patterns`, the repository's `.rgignore` and git-ignored paths until `.` / `<BS>`. mini.files' own keys stay (`h` / `H` / `L`, `m` / `'` bookmarks, `@` cwd, `g?`); delete, rename, copy and move are buffer edits (`dd`, `cw`, `yy` / `p`, `dd` / `p`) applied with `=` after a confirmation. The Neo-tree keys on top:

| Key | Action |
| --- | --- |
| `l` / `<CR>` | Enter the directory, or open the file; opening a file always closes the tree (visual `l` too) |
| `S` / `<S-CR>`, `s`, `t` | Open in a split, a vertical split, a tab (`:tab drop`), and close |
| `a` / `A` | Prompt for a new file (`dir/` = directory, `a/b.lua` nests) / directory in the directory under the cursor, create it, close the tree; a new file opens |
| `.` / `<BS>` | Show / hide ignored entries |
| `f` / `<C-x>` | Filter file names / clear the filter |
| `R` / `P` | Re-read the disk / toggle preview |
| `O` / `Y` | Open with the system / copy the path, name or URI |
| `N` / `<Leader>p` | yazi in a kitty window / show the image (kitten icat) |
| `<C-a><C-a>` | Mention the entry (visual: the selected entries) in omp |
| `q` / `Q` / `<C-q>` / `<C-e>`, `?` | Close, help |

### UI toggles

`<Leader>u` + `d` diagnostics, `l` diagnostic virtual lines, `f` format on save, `n` line numbers, `r` relative numbers, `w` wrap, `s` spell, `c` conceal, `i` inlay hints, `t` treesitter, `I` indent guides, `x` dim, `z` zen, `Z` zoom, `a` animations, `S` smooth scroll, `p` / `h` profiler.

## Development

Lua is formatted with StyLua (`.stylua.toml`) and linted with Selene (`selene.toml`, `neovim.yml`). Run `:Lazy update` to update plugins, then commit `lazy-lock.json`.
