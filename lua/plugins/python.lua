--- Python: ruff lints, sorts imports and formats; ty is the language server
--- (types, completion, hover, navigation), which ruff does not do. Both come
--- from community.lua's subpacks; the ruff one turns ruff's hover off, so
--- hover is ty's alone.
---
--- Lint rules: ruff's defaults (pyflakes `F`, which covers unused imports and
--- variables and undefined names, plus pycodestyle errors `E4`/`E7`/`E9`) and
--- the extended set below. Everything lives in ruff's LSP settings, no
--- ruff.toml: a project's own [tool.ruff] / ruff.toml still wins
--- (configurationPreference = filesystemFirst).
---
--- No interpreter setup: ty and ruff find the environment themselves
--- ($VIRTUAL_ENV, an active Conda env, `.venv` in the project root, then
--- `python3` on PATH), so the base pack's venv-selector is turned off. A
--- project whose environment lives elsewhere sets
--- `[tool.ty.environment] python` in pyproject.toml.
--- @module plugins.python

---@type LazySpec
return {
  {
    "AstroNvim/astrolsp",
    optional = true,
    ---@type AstroLSPOpts
    opts = {
      config = {
        ruff = {
          init_options = {
            settings = {
              configurationPreference = "filesystemFirst",
              lint = {
                extendSelect = {
                  "I", -- isort: import order (fixed on save)
                  "B", -- flake8-bugbear: likely bugs, mutable defaults
                  "UP", -- pyupgrade: syntax for the target Python version
                  "SIM", -- flake8-simplify
                  "C4", -- flake8-comprehensions
                  "RUF", -- ruff's own: unused noqa, mutable class defaults, ...
                },
              },
            },
          },
        },
        ty = {
          settings = {
            ty = {
              -- ruff reports syntax errors too; one copy of each is enough
              showSyntaxErrors = false,
            },
          },
        },
      },
    },
  },
  -- ty and ruff find the virtualenv themselves
  { "linux-cultist/venv-selector.nvim", enabled = false },
}
