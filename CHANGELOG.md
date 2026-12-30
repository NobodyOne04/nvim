# Changelog

## Unreleased

### Added
- `\cV` shows a CSV or TSV as an aligned table with the header kept in view (csvview.nvim); run `make sync` once to install it
- Go tests with the Python keys: `\Tn` nearest, `\Tf` file, `\Ta` module, `\Ts` summary, `\To` output (neotest-golang, gotestsum); run `make sync` and `make lsp` once to install them
- Python debugging: `F5` debugs the file, `\dt` the pytest test under the cursor, `\dl` the last one, with the project's own Python; run `make lsp` once to install debugpy
- Python tests (neotest, pytest): `\Tn` nearest, `\Tf` file, `\Ta` all, `\Ts` summary, `\To` output; run `make sync` once to install it
- YAML: completion, checks against known schemas (GitHub Actions, compose, ...) and `\cf` formatting, through yaml-language-server; run `make lsp` once to install it
- Ruff next to Pyright in projects that configure it: its findings, fixes and import sorting in `\ca`, and `\cf` formats with it unless the project sets up black; run `make lsp` once to install it
- `\m` pins a file to the front of the buffer line, `\1`-`\4` jump to the first four; pins come back with the session (`\qs`)
- Rust: syntax highlighting and folds (the parser installs itself on the next start)
- `\cj` splits a call, list, dict or struct into one item per line, and joins it back (TreeSJ); run `make sync` once to install it
- `\cm` renders Markdown in the current buffer (render-markdown.nvim), off until pressed; run `make sync` once to install it
- File browser: `\fb` is a larger rounded float with the folder as its title and a live preview; split oil shows the folder in a header line; `\E` opens a file tree sidebar
- The first four buffers show the digit that `\1`-`\4` jump to
- Claude split: Alt-h/j/k/l leave it while typing (terminal mode, every terminal), Alt-q scrolls its output in Normal mode; Esc goes to Claude
- `\ak` asks Claude inline: type a request about the cursor line or selection without leaving the buffer
- `Ctrl-p`, `\fw`, `\rp` and `\rw` cover the whole repo of the open file, as `Ctrl-f` does
- Claude Code in nvim (claudecode.nvim): `\a` keys to send code, review its diffs; `\ai` toggles Copilot hints
- ADR files: `gd` on a link opens the ADR it points to, `gpd` peeks it in a float
- ADR files (`.adr`) get a green gavel icon in the file browser, picker and buffer tabs
- README: every hotkey, including the split, surround, multi-cursor and merge-conflict keys; `make check` fails when one is missing
- Decision records in `docs/adr/`: twelve ADRs for the config's existing decisions
- ADR files (`.adr`): markdown highlighting, a picker, `]A`/`[A` between them, keys to decide a Proposed ADR, coloured status
- `make check` loads every plugin and opens a file per language; plugin errors fail it
- `CLAUDE.md`: how to work on this repo with Claude Code
- Go debugging (delve), reload of files changed outside nvim (#1)
- Start screen shows the logo and wordmark of the running OS (#1)
- Jupyter notebooks: open, run and edit `.ipynb` (#1)
- tmux navigation: Alt-h/j/k/l across nvim splits and tmux panes (#1)

### Fixed
- Notebooks: a save that fails keeps your edits and the window open; one without a kernel opens; one that can't be converted shows as raw JSON (before, `:w` replaced it with an empty file); language servers start when a notebook is the first file; image.nvim no longer builds a LuaRock
- `\rp` and `\rw` find a repo whose path has characters like `#`; the buffer numbers cost one lookup per redraw; `make check` only accepts a key from the README's key tables
- CI installs rust-analyzer, which `make check` starts since it opens a `.rs` file
- `\As` changes both ADRs or neither: a failed write no longer leaves a one-way link, unsaved edits are kept, and the ADR you started from is the one that changes
- Rust files get a language server (rustup's rust-analyzer), so `gd`, `gpd` and `K` work there
- Python tests run in the project's own `.venv`, not in the environment nvim was started from; a missing pytest names the environment
- `make install` never runs its steps in parallel (`make -j` started nvim before it was installed); the Python REPL falls back to `python3` when `ipython` isn't installed (Codex audit)
- `Ctrl-f` greps the whole repo of the open file, also when nvim was started in a subfolder; `\fg` stays local
- Skip sensitive files in automatic AI context and wait for a notebook action before starting a kernel
- Claude knows the file and line as soon as it connects, without moving the cursor first
- `\jn` moves to the next cell only after the cell was sent; cancelling the kernel picker changes nothing
- Claude sees the line under the cursor, not just the file name
- CI verifies the editor download, checks real Python and Go diagnostics and formatting, and catches slow starts
- `make check` fails when nvim exits with an error but prints nothing
- Alt-h/j/k/l stops at the screen edge as intended: smart-splits had renamed its options and was wrapping
- Large files reached through symlinks keep lightweight highlighting. Defer decorations and limit idle file checks to the current buffer
- Resizing the terminal keeps you in the same tab and window
- snacks.nvim loads with the priority it asks for (1000)
- `gg=G` keeps the tabs of a Makefile; Copilot works in the first file; `gd` follows links in an ADR also with a language server; `:2,3Format` includes the last line; pytest runs in the project's folder

### Changed
- README and CLAUDE.md: the measured start time, the update steps and every config file
- GEMINI.md: Antigravity context file based on CLAUDE.md
- `lazy-lock.json` no longer lists hererocks, unused since image.nvim stopped building a LuaRock; `make sync` left the file changed each time
- Yank history (`\y`) stays in memory: it is no longer saved to disk and no longer collects text copied in other apps; the history saved so far is emptied on the next start
- Plugins, language servers (mason), treesitter parsers and the notebook python host live in `/opt/archminimal/plugins/nvim` (`$ARCHMINIMAL_PLUGINS/nvim`), outside home; machines without `/opt/archminimal` keep `~/.local/share/nvim`
- Markdown and ADR links: the label in the cyan accent, underlined; the path greyed out
- ADRs rewritten in the new template (purpose, technical details, technologies and alternatives), with the implementation details
- lua_ls: the `globals = { "vim" }` workaround is gone; lazydev already provides the Neovim API
- Apache-2.0 license: LICENSE file, linked from the README
