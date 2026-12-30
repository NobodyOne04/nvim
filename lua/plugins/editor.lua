-- Finding, moving and editing text; files; sessions.
local function telescope(picker, opts)
	return function() require("telescope.builtin")[picker](opts) end
end

-- the repo of the open file, wherever nvim was started; nil without a file or a repo
local function repo()
	local file = vim.bo.buftype == "" and vim.api.nvim_buf_get_name(0) ~= ""
	return file and vim.fs.root(0, ".git") or nil
end

-- search that repo; without one, nvim's folder
local function in_repo(picker)
	return function() require("telescope.builtin")[picker]({ cwd = repo() }) end
end

-- grug-far runs in nvim's folder: name the repo as the path when that is somewhere else
local function replace(open, prefills)
	local root = repo()
	prefills = prefills or {}
	prefills.paths = root and root ~= vim.uv.cwd() and root:gsub(" ", "\\ ") or nil -- its Paths field only unescapes spaces
	require("grug-far")[open]({ prefills = prefills })
end

return {
	-- Telescope now loads on first use (it no longer has to open directories;
	-- oil does that), which takes it off the startup path.
	{
		"nvim-telescope/telescope.nvim",
		cmd = "Telescope",
		dependencies = {
			"nvim-lua/plenary.nvim",
			-- native fzf sorter, much faster on big repos (needs make + cc)
			{ "nvim-telescope/telescope-fzf-native.nvim", build = "make", cond = vim.fn.executable("make") == 1 },
		},
		keys = {
			{ "<C-p>", in_repo("find_files"), desc = "Find files" },
			{ "<C-f>", in_repo("live_grep"), desc = "Live grep (project)" },
			{ "<leader>bb", telescope("buffers"), desc = "Buffers" },
			{ "<leader>fh", telescope("help_tags"), desc = "Help" },
			{ "<leader>fg", telescope("live_grep", { search_dirs = { "." } }), desc = "Live grep (cwd)" },
			{ "<leader>fr", telescope("oldfiles"), desc = "Recent files" },
			{ "<leader>fd", telescope("diagnostics"), desc = "Diagnostics" },
			{ "<leader>fs", telescope("lsp_document_symbols"), desc = "Symbols in file" },
			{ "<leader>fw", in_repo("grep_string"), desc = "Grep word under cursor" },
			{ "<leader>fk", telescope("keymaps"), desc = "Keymaps" },
		},
		config = function()
			local telescope_ = require("telescope")
			telescope_.setup({
				defaults = {
					prompt_prefix = "  › ",
					selection_caret = "▍ ",
					entry_prefix = "  ",
					sorting_strategy = "ascending",
					layout_config = { prompt_position = "top", width = 0.85, height = 0.8, preview_width = 0.55 },
					borderchars = { "─", "│", "─", "│", "╭", "╮", "╯", "╰" },
					file_ignore_patterns = { "%.git/", "node_modules/", "__pycache__/", "%.venv/" },
					path_display = { "truncate" },
				},
				pickers = { find_files = { hidden = true } },
			})
			pcall(telescope_.load_extension, "fzf")
		end,
	},

	-- Directories as editable buffers: rename, move, create or delete files by
	-- editing lines, then :w. `-` opens the parent folder, `nvim .` opens here.
	-- Replaces telescope-file-browser (\fb still opens a file browser).
	{
		"stevearc/oil.nvim",
		lazy = false, -- must be loaded to open directories (`nvim .`)
		dependencies = { "nvim-tree/nvim-web-devicons" },
		init = function()
			-- the folder as a quiet header line, in split oil only (the float names it in its title)
			-- (on window entry, not OilEnter: the header belongs to the window, and a loaded oil
			-- buffer shown in a second window doesn't fire OilEnter again)
			vim.api.nvim_create_autocmd("BufWinEnter", {
				pattern = "oil://*",
				callback = function(ev)
					local win = vim.api.nvim_get_current_win()
					local dir = require("oil").get_current_dir(ev.buf) or ""
					local float = vim.api.nvim_win_get_config(win).relative ~= ""
					local bar = float and "" or "%#OilWinbar# " .. vim.fn.fnamemodify(dir, ":~"):gsub("%%", "%%%%")
					-- scope local, as oil does, so a file opened from here doesn't inherit the header
					vim.api.nvim_set_option_value("winbar", bar, { scope = "local", win = win })
				end,
			})
		end,
		keys = {
			{ "-", "<cmd>Oil<CR>", desc = "Open parent directory" },
			{
				"<leader>fb",
				function()
					local oil = require("oil")
					-- preview only when there is an entry: in an empty folder oil errors on it
					oil.open_float(nil, nil, function()
						if oil.get_cursor_entry() then oil.open_preview() end
					end)
				end,
				desc = "File browser",
			},
		},
		opts = {
			default_file_explorer = true,
			delete_to_trash = true, -- deleted lines go to the trash, not straight to oblivion
			columns = { "icon" },
			win_options = { cursorline = true },
			view_options = {
				show_hidden = true,
				is_always_hidden = function(name) return name == ".." or name == ".git" end,
			},
			float = {
				padding = 3,
				max_width = 0.8,
				max_height = 0.8,
				border = "rounded",
				preview_split = "right", -- \fb opens with the file under the cursor previewed beside it
				get_win_title = function(winid)
					local dir = require("oil").get_current_dir(vim.api.nvim_win_get_buf(winid)) or ""
					return " " .. vim.fn.fnamemodify(dir, ":~") .. " "
				end,
			},
			preview_win = { win_options = { number = false, relativenumber = false, signcolumn = "no" } },
			keymaps = {
				-- keep your global keys working inside oil
				["<C-p>"] = false, -- find files
				["<C-h>"] = false, ["<C-l>"] = false, -- side scroll
				["<C-s>"] = { "actions.select", opts = { vertical = true }, desc = "Open in vertical split" },
				["<C-x>"] = { "actions.select", opts = { horizontal = true }, desc = "Open in horizontal split" },
				["gp"] = "actions.preview",
				["gR"] = "actions.refresh",
				["q"] = { "actions.close", mode = "n" },
			},
		},
	},

	{
		"gbprod/yanky.nvim",
		event = "VeryLazy",
		keys = {
			{
				"<leader>y",
				function()
					require("telescope").load_extension("yank_history")
					vim.cmd("Telescope yank_history")
				end,
				desc = "Clipboard history",
			},
		},
		config = function()
			-- History of this session's yanks only: nothing on disk, nothing copied in other apps (passwords).
			if vim.g.YANKY_HISTORY then vim.g.YANKY_HISTORY = {} end -- saved by the old config; unset, shada would keep it
			local yanky = require("yanky")
			yanky.init_history = function() end -- takes the system clipboard at start
			yanky.setup({
				highlight = { on_put = true, on_yank = true, timer = 200 },
				ring = { storage = "memory", sync_with_numbered_registers = false }, -- shada saves registers
				system_clipboard = { sync_with_ring = false },
			})
			local map = vim.keymap.set
			-- normal AND visual, so every yank/put goes through the history
			map({ "n", "x" }, "y", "<Plug>(YankyYank)")
			map({ "n", "x" }, "p", "<Plug>(YankyPutAfter)")
			map({ "n", "x" }, "P", "<Plug>(YankyPutBefore)")
		end,
	},

	-- mini.nvim moved to the nvim-mini organisation
	{
		"nvim-mini/mini.jump2d",
		keys = { { "s", desc = "Jump anywhere" } },
		opts = { mappings = { start_jumping = "s" } },
	},

	{
		"nvim-mini/mini.ai",
		event = "VeryLazy",
		opts = {
			custom_textobjects = {
				-- ij / aj: a Jupyter `# %%` cell (lua/config/notebook.lua)
				j = function(ai_type) return require("config.notebook").textobject(ai_type) end,
			},
		},
	},

	{ "kylechui/nvim-surround", version = "*", event = "VeryLazy", opts = {} },

	-- Detects each file's indentation (tabs in Go and Makefiles, 2 or 4 spaces
	-- elsewhere) so new lines match the file instead of the global default.
	{ "NMAC427/guess-indent.nvim", event = { "BufReadPost", "BufNewFile" }, opts = {} },

	{
		"windwp/nvim-autopairs",
		event = "InsertEnter",
		opts = { check_ts = true, disable_filetype = { "TelescopePrompt", "vim" } },
	},

	-- Splits a call, list or literal into one item per line, and joins it back (ADR 0021).
	{
		"Wansmer/treesj",
		cond = vim.fn.has("nvim-0.12") == 1, -- like the parsers it uses (treesitter.lua)
		cmd = { "TSJToggle", "TSJSplit", "TSJJoin" },
		keys = { { "<leader>cj", "<cmd>TSJToggle<CR>", desc = "Split / join" } },
		opts = {
			use_default_keymaps = false,
			langs = {
				python = { argument_list = { split = { last_separator = true } } }, -- without it black joins a short call again
				go = { literal_value = { join = { space_in_brackets = false } } }, -- as gofmt writes it
			},
		},
	},

	{
		"mg979/vim-visual-multi",
		branch = "master",
		event = { "BufReadPost", "BufNewFile" }, -- default keys: <C-n> select word, <C-Down>/<C-Up> add cursor
	},

	{
		"akinsho/git-conflict.nvim",
		version = "*",
		event = "BufReadPre",
		opts = {
			default_mappings = true,
			disable_diagnostics = true,
			highlights = { incoming = "DiffAdd", current = "DiffText" },
		},
	},

	-- a navigable list of diagnostics / references / quickfix
	{
		"folke/trouble.nvim",
		cmd = "Trouble",
		keys = {
			{ "<leader>xx", "<cmd>Trouble diagnostics toggle<CR>", desc = "Diagnostics (project)" },
			{ "<leader>xb", "<cmd>Trouble diagnostics toggle filter.buf=0<CR>", desc = "Diagnostics (buffer)" },
			{ "<leader>xr", "<cmd>Trouble lsp toggle focus=false win.position=right<CR>", desc = "References / definitions" },
		},
		opts = {},
	},

	-- Search and replace across the project, with a live preview of every change.
	{
		"MagicDuck/grug-far.nvim",
		cmd = "GrugFar",
		keys = {
			{ "<leader>rp", function() replace("open") end, desc = "Replace in project" },
			{ "<leader>rp", function() replace("with_visual_selection") end, mode = "x", desc = "Replace selection in project" },
			{
				"<leader>rw",
				function() replace("open", { search = vim.fn.expand("<cword>") }) end,
				desc = "Replace word under cursor in project",
			},
		},
		opts = { headerMaxWidth = 80 },
	},

	-- Sessions: remembers open files per folder; \qs brings them back.
	{
		"folke/persistence.nvim",
		event = "BufReadPre",
		opts = {},
		keys = {
			{ "<leader>qs", function() require("persistence").load() end, desc = "Restore session (this folder)" },
			{ "<leader>ql", function() require("persistence").load({ last = true }) end, desc = "Restore last session" },
			{ "<leader>qd", function() require("persistence").stop() end, desc = "Don't save this session" },
		},
	},
}
