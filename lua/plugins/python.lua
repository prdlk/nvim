--- Python: ty is the language server (types, completion, hover, navigation),
--- ruff the linter and formatter (community.lua's ty and ruff subpacks; the
--- ruff one turns ruff's hover off, so hover is ty's alone).
---
--- No interpreter setup here: ty finds the environment itself, in order
--- $VIRTUAL_ENV, an active Conda/Pixi env, `.venv` in the project root, then
--- `python3` on PATH. A project with its environment elsewhere sets
--- `[tool.ty.environment] python` in pyproject.toml. `<Leader>lv`
--- (venv-selector, from the base pack) still switches it at runtime: it
--- restarts ty and ruff with the chosen VIRTUAL_ENV.
--- @module plugins.python

---@type LazySpec
return {
  "AstroNvim/astrolsp",
  optional = true,
  ---@type AstroLSPOpts
  opts = {
    config = {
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
}
