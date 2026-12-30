# nvim

My Neovim config: lazy.nvim, LSP via mason, treesitter, telescope, completion (blink.cmp), Copilot, databases
(dadbod), Python REPL (iron), debugging (dap), tests (neotest), Jupyter notebooks (molten), Claude Code in a split.
Styled to match the archminimal desktop: tokyonight moon with a
cyan accent, transparent background, rounded borders, quiet chrome, an Arch start screen.

- Starts in **~50 ms** (`make startup` measures it); almost everything loads on first use.
- **Neovim 0.12+** recommended (Arch ships 0.12). On 0.11 everything works except treesitter (basic highlighting
  instead), the sticky function header, split / join (`\cj`) and the undo tree; it tells you once.
- Plugin versions are pinned in `lazy-lock.json`, so every machine gets the same, tested set.

## Install

```bash
git clone git@github.com:NobodyOne04/nvim.git ~/projects/nvim && cd ~/projects/nvim
make install
```

`make install` runs:

| Step | What |
|---|---|
| `make tools` | ripgrep, fd, fzf, git, a C compiler, tree-sitter CLI, node, go, python, lazygit and the formatters (pacman / brew / apt / dnf) |
| `make link` | links this repo to `~/.config/nvim`; an existing config is moved to `~/.config/nvim.bak-<date>`, never deleted |
| `make sync` | installs plugins at the versions in `lazy-lock.json`, removes plugins the config no longer uses, fetches blink.cmp's fuzzy matcher |
| `make lsp` | installs pyright, lua_ls, bashls, ts_ls, gopls, yamlls, goimports, delve, debugpy, gotestsum and Ruff with mason (Rust uses rustup's `rust-analyzer`, per toolchain: `rustup component add rust-analyzer` in the project, or with `--toolchain <name>`) |
| `make notebook` | Jupyter support: a Python venv for molten at `/opt/archminimal/plugins/nvim/python-host` (pynvim, jupyter_client) and the `jupytext` CLI (`uv tool`) |

Updating an existing install: `git pull && make sync && make lsp`, then restart nvim.

Other targets: `make update` (update plugins, rewrite the lockfile, then commit it), `make check` (headless start, then
every plugin loaded and a file of each language opened; checks Pyright and gopls diagnostics and Python/Go formatting with `make lsp`, Black and Go installed), `make startup` (five runs, median limit 150 ms, override with `STARTUP_LIMIT_MS`), `make health`, `make unlink` (restore your previous config).

A [Nerd Font](https://www.nerdfonts.com) is needed for icons (`ttf-jetbrains-mono-nerd`; kitty picks up its symbols automatically).
Automatic Claude selection updates and Copilot suggestions skip common sensitive paths
including `.env*`, SSH and AWS files, credentials and private keys (see `lua/config/privacy.lua`).
Explicit commands and file access by external tools remain under your control.

Copilot: run `:Copilot setup` once; the token lives in `~/.config/github-copilot`.

## Layout

```text
init.lua                  leader, then config.* and plugins
lua/config/options.lua    editor options (folds, whitespace markers, splits)
lua/config/keymaps.lua    general keymaps, undo tree
lua/config/autocmds.lua   restore cursor, active-window cursor line, q closes helpers, diagnostics style
lua/config/lazy.lua       lazy.nvim bootstrap
lua/config/plugin_dir.lua where plugins, language servers, parsers and the notebook Python live
lua/config/adr.lua        ADR files: picker, links, status keys
lua/config/privacy.lua    paths Copilot and automatic Claude updates skip
lua/config/notebook.lua   Jupyter cells: find / run / jump / new cell, kernel picking
lua/plugins/ui.lua        theme, start screen + notifications + prompts (snacks), statusline, bufferline,
                          indent guides, scrollbar, gitsigns, which-key, color swatches, rendered Markdown, CSV table
lua/plugins/editor.lua    telescope, oil, yanky, jump2d, surround, autopairs, split / join (TreeSJ), guess-indent,
                          multi-cursor, git-conflict, trouble, grug-far, sessions
lua/plugins/coding.lua    completion (blink.cmp), lazydev, Copilot, Claude Code
lua/plugins/lsp.lua       mason, servers (Pyright, Ruff, gopls, ...), LSP keymaps, goto-preview, formatting
lua/plugins/treesitter.lua parsers, syntax folds, sticky function header
lua/plugins/tools.lua     dadbod, iron, distant, dap, neotest
lua/plugins/notebook.lua  Jupyter: jupytext, molten, image.nvim
lua/plugins/tmux.lua      moving and resizing across nvim splits and tmux panes (smart-splits)
scripts/                  what the make targets run; scripts/test/ holds the tests `make check` runs
docs/adr/                 why the config is the way it is
```

## Keys

Leader is `\` (as before; it was never set explicitly). For Space, change `mapleader` in `init.lua`.
Press `\` and wait to see every leader key; `\fk` searches all of them. `<M-x>` is Alt+x. This table lists every key
the config sets (`make check` fails when one is missing) and the defaults of the plugins worth knowing.

| Keys | Action |
|---|---|
| `nvim` (no file) | start screen: `f` find, `g` grep, `r` recent, `e` files, `s` restore session, `G` lazygit, `c` config, `q` quit; `1`–`5` open a recent file |
| `<C-p>` / `<C-f>` | find files / live grep, in the open file's whole repo |
| `\fg` `\fh` `\fr` `\fd` `\fs` `\fw` `\fk` | grep in cwd / help / recent files / diagnostics / symbols / word under cursor (whole repo) / **keymaps** |
| `-` | **file browser** (oil) on the current file's folder: edit names and `:w` to rename, move, create, delete (to trash) |
| `\fb` | the same file browser in a float, with a preview of the file under the cursor (`q` closes, `g?` help, `gp` toggles the preview, `<C-s>`/`<C-x>` open in split) |
| `\E` | **file tree** sidebar (snacks explorer): git status and diagnostics per file; `l`/`h` open/close a folder, `H` hidden files, `]g`/`[g` next/previous change, `?` help. A view only: create, rename and delete files in oil (`-`) |
| `\bb` | buffers |
| `<Tab>` / `<S-Tab>` / `\e` | next / previous buffer / close buffer (**now keeps your splits**) |
| `\m` / `\1` `\2` `\3` `\4` | pin / unpin buffer, jump to buffer 1–4 (pinned ones first, kept in `\qs`) |
| `s` | jump anywhere (mini.jump2d) |
| `<M-h>` `<M-j>` `<M-k>` `<M-l>` | move to the split or tmux pane on the left / below / above / right |
| `<M-H>` `<M-J>` `<M-K>` `<M-L>` | resize the split in that direction (Alt+Shift) |
| `y` `p` `P` | copy, paste after / before; every copy is kept for `\y` |
| `\y` | yank history (this session's; not kept after nvim closes) |
| `\cp` | copy the file's absolute path |
| `\td` | TODOs |
| `\rp` / `\rw` | **search & replace in the open file's repo** (grug-far; in visual mode `\rp` uses the selection) / for the word under the cursor |
| `\u` | **undo tree** (Neovim 0.12, built in) |
| `ys` `cs` `ds` / `S` (visual) | **surround**: add (`ysiw"`), change (`cs"'`), delete (`ds"`) / around the selection |
| `gcc` / `gc` | comment the line / a motion or the selection |
| `\cj` | **split / join** the call, list, dict or struct under the cursor: one item per line, or all on one line (`.` repeats) |
| `<` `>` (visual) | indent left / right and keep the selection |
| `<C-n>` / `<C-Down>` `<C-Up>` / `\\A` | **several cursors**: on the word, again for its next use / add one below / above / on every use of the word |
| `af` `if` `aa` `ia` `aq` `iq` `ab` `ib` | text objects after `d`, `c`, `y`, `v`: function call, argument, quotes, brackets (`a` around, `i` inside) |
| `za` `zc` `zo` `zM` `zR` | **folds** by syntax: toggle / close / open / close all / open all |
| `\gg` / `\gl` | **lazygit** in a float / git history of this file |
| `\qs` / `\ql` / `\qd` | **restore session** for this folder / last session / don't save this one |
| `\n` | notification history |
| `gd` `gD` `K` | definition / declaration / hover (every language server) |
| `\rn` `\ca` `\ch` | rename (in a small box at the cursor) / code action (in a picker; in Ruff projects also fix all and sort imports) / toggle inlay hints |
| `]]` `[[` | **next / previous use** of the word under the cursor (all uses are highlighted) |
| `gpd` `gpi` `gpr` `gpt` `gpD` `gP` | peek definition / implementation / references / type / declaration, close previews |
| `gl` | diagnostics for the line |
| `\cf` or `:Format` | format (Python: Ruff where the project configures it and not black, otherwise black) |
| `\ct` | toggle the sticky function header |
| `\cm` | toggle rendered Markdown in this buffer (works in `.adr` files too) |
| `\cV` | toggle the **CSV table**: aligned columns, header kept in view (another delimiter: `:CsvViewToggle delimiter=;`) |
| `\xx` `\xb` `\xr` | diagnostics list (project / buffer), references (trouble) |
| `]h` `[h` `\hp` `\hs` `\hr` `\hb` | next/prev git hunk, preview, stage, reset, blame |
| `co` `ct` `cb` `c0` / `]x` `[x` | in a **merge conflict**: keep ours / theirs / both / none; next / previous conflict |
| `\db` | database UI |
| `\sc` `\sf` `\sl` `\s<cr>` / `\s<space>` `\sq` `\cl` | send motion or selection / file / line / Enter to the REPL; interrupt, quit, clear it |
| `]j` `[j` `\j…` `ij` `aj` | Jupyter cells: next / previous, run and more (see [Jupyter notebooks](#jupyter-notebooks)), select a cell |
| `\Af` | **ADRs** (`.adr`, opened as markdown): pick one, showing status and title |
| `gd` `gpd` `]A` `[A` `\Aa` `\Ar` `\Ad` `\As` | in an ADR: open / peek (float) the linked ADR under the cursor; next / previous ADR; set status to Accepted / Rejected / Deprecated / Superseded (asks which ADR replaces it, links both). Only a **Proposed** ADR can change |
| `\du` `\bp` `F5` `F10` `F11` `F12` | debug UI, breakpoint, continue, step over / into / out |
| `\dt` `\dl` | Go and Python: debug the test under the cursor / the last one debugged. `F5` in a Python file debugs the file, in the project's `.venv` (delve and debugpy, installed by `make lsp`) |
| `\Tn` `\Tf` `\Ta` `\Ts` `\To` | Python and Go: run nearest test / current file / whole project (Go: the module and those inside it), toggle summary, test output (`pytest` must be installed in the project; Go uses gotestsum, installed by `make lsp`) |
| `<C-d>` `<C-u>` | 10 lines down / up and recenter |
| `<C-h>` `<C-l>` | scroll 10 columns left / right |
| `<Esc>` | clear search highlight |
| `q` | close a helper window (help, quickfix, man, notifications, undo tree, search & replace) |
| completion | `<C-n>` `<C-p>` select, `<CR>` confirm, `<C-Space>` open / docs, `<C-e>` close, `<C-b>` `<C-f>` scroll docs, `<C-l>` `<C-h>` jump in snippets, `<C-k>` signature |
| Copilot | `<Tab>` accepts, `<M-]>` `<M-[>` next / previous suggestion, `\ai` toggle inline hints |
| `\ac` `\af` `\ar` `\am` | **Claude Code**: toggle / focus the Claude split, resume a session, pick the model |
| `\as` `\ab` | send the selection (visual; in oil: the file) / the buffer to Claude, then type what to do with it |
| `\ak` | **ask Claude inline** (Cmd+K): type a request about the cursor line or the selection in a prompt box; it goes to Claude as `@file#Lx-y <request>` (starts Claude if needed) |
| `\aa` `\ad` | accept / reject the diff Claude proposes |
| in the Claude split | `<M-h>` `<M-j>` `<M-k>` `<M-l>` move to the next split or tmux pane, straight from typing (as in any terminal); `<M-q>` Normal mode on Claude's output (`j`/`k`, `gg`/`G`, `/`, `y`), `i` back to Claude; `<Esc>` always goes to Claude (its `/vim` mode, double-Esc rewind) |

## Jupyter notebooks

`nvim notebook.ipynb` opens the notebook as a Python script: each cell starts
with a `# %%` line (`# %% [markdown]` for text cells). Completion, pyright and
formatting work as in any `.py` file. `:w` writes the changes back into the `.ipynb`
and keeps its outputs, including the ones you just ran.

Code runs in a real Jupyter kernel (molten). Output appears under each cell, and
plots are drawn in the terminal (Ghostty / kitty graphics). Opening a notebook leaves the kernel stopped. Start it with `\ji` or run a cell
only when you trust the project. Start before editing to restore saved outputs, since edits can prevent cell matching.
Molten uses the saved kernel,
then the project's `.venv` as a fallback, or asks you to pick. The keys
work in plain `.py` files too: a file without `# %%` lines is one cell. The
statusline shows the kernel.

One-time setup:

```sh
make notebook                            # python host for molten + jupytext
make kernel VENV=~/projects/foo/.venv    # per project: ipykernel + register it as "foo"
```

| Keys | Action |
|---|---|
| `]j` `[j` | next / previous cell |
| `ij` `aj` | the cell's code / the whole cell (`vij`, `yaj`, `daj`...) |
| `\jr` / `\jn` | run cell / run cell and go to the next one (adds one at the end) |
| `\ja` `\jA` `\jb` | run all / everything up to here / from here down |
| `\jl` / `\jr` (visual) | run line / selection |
| `\jc` / `\jm` | new code / markdown cell below |
| `\jo` / `\jh` | open the output in a float and enter it (scroll long output) / hide it |
| `\jd` / `\jD` | delete this cell's output / all outputs |
| `\jx` / `\jR` | interrupt / restart the kernel (clears outputs) |
| `\jp` | open the plot in the system image viewer |
| `\ji` | start a kernel (or attach another one) |

Notes: while a notebook is open, jupytext keeps a `notebook.py` next to it and
deletes it when you close the buffer. If a `notebook.py` already exists, it is
used as the notebook's text and left in place. In tmux, images need `set -g
allow-passthrough on`.

## Design pass (November 2026)

Look:

- **Start screen** with the Arch logo in the desktop's cyan, the wordmark, shortcuts, recent files and startup time.
- **Whitespace**: indentation is drawn as thin guides, for tabs too (Go, Makefiles), instead of an arrow per tab
  and a dot per space. Trailing spaces, mid-line tabs and lines running past the edge are still marked.
  For the old dots, add `space = "·", eol = "↴"` to `listchars` in `options.lua`.
- **Diagnostics**: signs and underlines on every affected line; the message only on the line you're on.
- **Statusline**: OS logo (Arch / Apple, as in the zsh prompt), `recording @q` while recording a macro (there was
  no indicator before), search count, language server names.
- **Folds** follow the syntax tree; a folded block keeps its colors. Cursor line only in the focused split.
- Completion menu, docs and signature help, notifications, the rename box and code-action picker all share the
  same rounded, cyan-accented style. `#rrggbb` colors get a swatch.

Same number of plugins (47 then), more features, faster start:

| Change | Why |
|---|---|
| nvim-cmp + cmp-nvim-lsp, -buffer, -path, -cmdline, cmp_luasnip, LuaSnip, lspkind → **blink.cmp** | one plugin instead of eight; native fuzzy matcher that forgives typos; docs and function signature while you type |
| telescope-file-browser → **oil.nvim** | edit folders like text; telescope no longer loads at startup |
| + **snacks.nvim** | start screen, notifications, rename box, picker for code actions, buffer delete that keeps splits, highlight + jump between uses of a word, lazygit float, fast big files |
| + **nvim-treesitter-context** | sticky function / class header while scrolling |
| + **grug-far.nvim** | project-wide search & replace with a live preview |
| + **guess-indent.nvim** | new lines match each file's indentation (tabs in Go, 2 or 4 spaces elsewhere) |
| + **persistence.nvim** | sessions per folder |
| + **lazydev.nvim** | Neovim API types and completion when editing this config |
| + **mini.hipatterns** | color swatches |
| built into Neovim 0.12, no plugin | undo tree (`\u`) |
| + parsers | QML (Quickshell), Terraform/HCL, go.mod, git commit/rebase/config, diff, ini, xml, csv, ssh config |

Fixed:

- **Several icons were empty**: error / warning / info signs in the sign column, the git "deleted line" sign, the
  branch icon. The characters had been lost when the files were written; they're now in place.
- mini.nvim moved to the `nvim-mini` GitHub organisation; specs updated (`make sync` switches existing clones).

Tested on Arch (Neovim 0.12.6, upgrade from the previous config with `make sync`, screenshots in kitty) and macOS
(Neovim 0.12.6, linked over an old config, Go checked end to end in a real project).

## More plugins worth a look (not added)

| Plugin | Why |
|---|---|
| `ThePrimeagen/harpoon` (branch `harpoon2`) | pin 4–5 files and jump between them instantly |
| Neovim 0.12 `ui2` | new message UI without "Press ENTER"; experimental, and in testing it dropped keystrokes typed while messages arrived, so it's off |

## Earlier review (November 2026)

- Treesitter crashed on fresh installs (plugin moved to an incompatible rewrite, old API, nothing pinned): now
  `main` branch with the new API, pinned.
- Go had no `gd`/`K`/rename: keymaps now come from an `LspAttach` handler, so every server gets them.
- Completion was configured twice; lspkind icons never showed; `\f` (format) waited a full second (moved to `\cf`);
  `<C-h>`/`<C-l>` did nothing (wrap was on); opening a Python file cost ~480 ms (unused providers disabled);
  nvim-scrollbar pinned to `v1` before its breaking v2; Makefile paths and the link step fixed; lockfile pins
  everything; Copilot is a managed plugin.

## License

Apache License 2.0. See [LICENSE](LICENSE).
