# GEMINI.md: Neovim config

Antigravity context file for `NobodyOne04/nvim`, derived from `CLAUDE.md`. Read `CLAUDE.md` as the
canonical project guide, `docs/adr/` before changing a recorded decision (latest: ADR-0022), and
`README.md` for user-facing docs (install, keys, notebooks).

My Neovim config (lazy.nvim), shared across macOS and Arch Linux. `~/.config/nvim` is a symlink to
this repo, so **the checked-out branch is the live editor**: a feature branch left checked out is
what every `nvim` instance runs, and it never reaches the other machine.

## Map: where a change goes

| Change | File |
|---|---|
| leader (`\`, kept from the old config) | `init.lua` |
| options, providers (python host) | `lua/config/options.lua` |
| keymaps not tied to a plugin | `lua/config/keymaps.lua` |
| autocmds, diagnostics look | `lua/config/autocmds.lua` |
| lazy.nvim bootstrap/setup | `lua/config/lazy.lua` |
| plugin/mason/parser/python-host directory | `lua/config/plugin_dir.lua` (`$ARCHMINIMAL_PLUGINS/nvim` or `/opt/archminimal/plugins/nvim` when `/opt/archminimal` exists; else `vim.fn.stdpath("data")`) |
| sensitive-file guards for Copilot and AI context | `lua/config/privacy.lua` |
| Jupyter cell helpers (`# %%`) | `lua/config/notebook.lua` |
| ADR files (`.adr`: picker, status keys) | `lua/config/adr.lua`, wired in `autocmds.lua` |
| decision records | `docs/adr/NNNN-*.adr`, index `docs/adr/README.md` |
| plugin specs, by theme | `lua/plugins/{core,editor,coding,lsp,treesitter,ui,tools,notebook,tmux}.lua` |
| colours, start screen, statusline | `lua/plugins/ui.lua` (palette locals at top; `on_highlights`) |
| language server list | `lua/plugins/lsp.lua` `servers` **and** `Makefile` `SERVERS` (keep in sync); Rust uses rustup's `rust-analyzer`, enabled after mason |
| treesitter parsers | `lua/plugins/treesitter.lua` `parsers` (also read by `scripts/ts-install.lua`) |
| formatter | `lua/plugins/lsp.lua` conform `formatters_by_ft`, plus `scripts/install-tools.sh` (Ruff comes from mason) |

Plugin keymaps live in the plugin spec (`keys = {…}`), not in `keymaps.lua`. New `<leader>` group:
add it to which-key's `spec` in `lua/plugins/ui.lua`.

## Rules

- **Lazy-load** everything that can (`keys`, `cmd`, `ft`, `event`). Startup is ~25 ms; keep it there
  (`make startup`). Use `lazy = false` only when required at startup (colorscheme, snacks, oil,
  smart-splits, jupytext) and explain why in a comment.
- **Keys:** check clashes before binding: `nvim --headless "+verbose map <key>" +qa`, which-key
  groups, tmux (`~/projects/tmux/conf/keys.conf`), and Ghostty. Intentionally taken: `s`
  (mini.jump2d), `<C-h>/<C-l>` (side scroll; insert: snippet jump), `<Tab>` (next buffer; insert:
  Copilot), `]]`/`[[` (LSP word jumps), Alt-h/j/k/l (smart-splits ↔ tmux panes), `<C-p>` find files,
  `<C-f>` grep.
- **Look:** one cyan accent `#00e5ff`, transparent backgrounds, rounded borders, quiet UI. Reuse
  palette locals in `ui.lua`; new plugin highlights go in tokyonight's `on_highlights`.
- **Both OSes:** branch with `vim.fn.has("mac")`; OS logo detection lives in `ui.lua` (`detect_os`).
- **Upstream option renames:** old keys are often silently ignored (e.g. smart-splits `at_edge`).
  Check `:checkhealth <plugin>` after adding or updating a plugin.
- **Lockfile:** commit `lazy-lock.json` whenever plugins change.
- **README keys table:** every hotkey must be listed in `README.md` in the same commit.
  `scripts/test/readme-keys.lua` (run by `make check`) catches missing keys we define; plugin
  defaults (surround, git-conflict, goto-preview, etc.) must be checked and added manually.
- Comment the *why*, briefly.

## Commands and checks

```sh
make check      # needs make lsp (Ruff included), black and Go for real diagnostics/formatting tests:
                # 1) plain headless start
                # 2) scripts/check.lua: loads every plugin, opens a file per language, captures
                #    vim.notify errors, and runs scripts/test/*.lua
make startup    # 5 timed starts; median limit STARTUP_LIMIT_MS (150 ms default)
nvim --headless "+checkhealth <name>" "+w! /path/out.txt" +qa!
```

`Makefile` `SERVERS`: `pyright lua-language-server bash-language-server typescript-language-server gopls yaml-language-server goimports delve debugpy gotestsum ruff`.

## Gotchas

1. **Headless hides errors.** `vim.notify` is silent under `--headless`; `nvim --headless +qa` can
   pass with a broken lazy-loaded plugin. Always use `make check`.
2. `--startuptime /dev/stdout` prints nothing headless; use `make startup`.
3. Lazy-loaded plugins aren't set up until triggered: run `"+Lazy! load all"` before inspecting
   them headless.
4. LSP needs startup time in headless checks: `vim.defer_fn(…, 8000)` before `vim.diagnostic.get(0)`.
5. molten's commands come from `:UpdateRemotePlugins` (`make notebook`); don't add a `cmd` lazy
   trigger. The python host is `<plugin_dir>/python-host` (set in `options.lua`).
6. `nvim-treesitter` uses the `main` branch (Neovim 0.12+ API). Never use the old
   `require("nvim-treesitter.configs")` setup.
7. `:checkhealth` noise to ignore: optional tools (java, php, julia, luarocks), Snacks image checks
   (no terminal headless), and jupytext's health crash (upstream plugin bug).

## Workflow

- Follow `github-flow` and `commit-style`: branch from `main`, add a `CHANGELOG.md` line, get review
  before first push, open a PR in the browser. Never commit to `main`, push to `main`, or merge a PR.
- Follow the active role rule (`~/.gemini/config/plugins/zero-g/rules/agy-role.md`) for whether you
  have writer rights in the current session.
- Because the checkout is the live config: after pushing a branch, switch back to `main` unless
  trying the change out; after a merge, `git switch main && git pull`.
- After a merge, remind the owner to `git pull` on the other machine and run `make sync` if
  `lazy-lock.json` changed.
- Ask before running `make install`, `make tools`, `make link`/`unlink`, `make update` (rewrites
  `lazy-lock.json`), or touching installed plugin code under `<plugin_dir>/lazy`.
