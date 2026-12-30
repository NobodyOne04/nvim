-- Completion, snippets, Copilot.
--
-- blink.cmp replaces nvim-cmp and its seven helpers (cmp-nvim-lsp, -buffer,
-- -path, -cmdline, cmp_luasnip, LuaSnip, lspkind): one plugin with a native
-- fuzzy matcher that forgives typos, docs beside the menu, and the function
-- signature while you type. Same keys as before; <Tab> stays free for Copilot.
return {
	{
		"saghen/blink.cmp",
		-- release tags ship a prebuilt fuzzy matcher (no Rust toolchain needed);
		-- `make sync` downloads it
		version = "1.*",
		event = { "InsertEnter", "CmdlineEnter" },
		dependencies = { "rafamadriz/friendly-snippets" },
		opts = {
			keymap = {
				preset = "none",
				["<C-n>"] = { "show", "select_next", "fallback" },
				["<C-p>"] = { "show", "select_prev", "fallback" },
				["<Down>"] = { "select_next", "fallback" },
				["<Up>"] = { "select_prev", "fallback" },
				["<CR>"] = { "accept", "fallback" },
				["<C-Space>"] = { "show", "show_documentation", "hide_documentation" },
				["<C-e>"] = { "hide", "fallback" },
				["<C-b>"] = { "scroll_documentation_up", "fallback" },
				["<C-f>"] = { "scroll_documentation_down", "fallback" },
				-- jump inside snippets (Tab stays free for Copilot)
				["<C-l>"] = { "snippet_forward", "fallback" },
				["<C-h>"] = { "snippet_backward", "fallback" },
				["<C-k>"] = { "show_signature", "hide_signature", "fallback" },
			},
			appearance = { nerd_font_variant = "mono" },
			completion = {
				list = { selection = { preselect = true, auto_insert = false } },
				menu = {
					border = "rounded",
					scrollbar = false,
					draw = {
						treesitter = { "lsp" },
						columns = { { "kind_icon" }, { "label", "label_description", gap = 1 }, { "kind" } },
						-- on the : line, just the names (no "Property" labels next to commands)
						components = {
							kind_icon = {
								text = function(ctx) return vim.fn.mode() == "c" and "" or ctx.kind_icon .. ctx.icon_gap end,
							},
							kind = { text = function(ctx) return vim.fn.mode() == "c" and "" or ctx.kind end },
						},
					},
				},
				documentation = { auto_show = true, auto_show_delay_ms = 250, window = { border = "rounded" } },
				ghost_text = { enabled = false }, -- Copilot already draws ghost text
			},
			signature = { enabled = true, window = { border = "rounded", show_documentation = false } },
			sources = {
				default = { "lsp", "path", "snippets", "buffer" },
				per_filetype = {
					-- Neovim API completion while editing this config
					lua = { inherit_defaults = true, "lazydev" },
					-- database-aware completion (vim-dadbod-completion)
					sql = { "dadbod", "snippets", "buffer" },
					mysql = { "dadbod", "snippets", "buffer" },
					plsql = { "dadbod", "snippets", "buffer" },
				},
				providers = {
					lazydev = { name = "LazyDev", module = "lazydev.integrations.blink", score_offset = 100 },
					dadbod = { name = "Dadbod", module = "vim_dadbod_completion.blink" },
				},
			},
			-- completion on : (commands, paths) and / (words in the buffer), as before
			cmdline = {
				keymap = { preset = "cmdline" },
				completion = { menu = { auto_show = true }, list = { selection = { preselect = false } } },
			},
			fuzzy = { implementation = "prefer_rust_with_warning" },
		},
	},

	-- Types and completion for the Neovim API while editing this config
	-- (replaces the old `globals = { "vim" }` workaround).
	{
		"folke/lazydev.nvim",
		ft = "lua",
		opts = { library = { { path = "${3rd}/luv/library", words = { "vim%.uv" } } } },
	},

	-- Copilot. <Tab> accepts a suggestion. Auth: :Copilot setup (token stays in ~/.config/github-copilot).
	-- In insert: <M-]>/<M-[> cycle suggestions (plugin defaults); <M-\> is tmux's split, so unused.
	{
		"github/copilot.vim",
		cmd = "Copilot",
		event = "InsertEnter",
		init = function()
			vim.api.nvim_create_autocmd({ "BufReadPre", "BufNewFile", "BufFilePost", "BufEnter" }, {
				callback = function(ev) require("config.privacy").protect(ev.buf) end,
			})
		end,
		-- it starts its client on VimEnter, long gone by the first insert: the first file got no suggestions
		config = function()
			if vim.v.vim_did_enter == 1 then vim.fn["copilot#Init"]() end
		end,
		keys = {
			{
				"<leader>ai",
				function()
					local on = vim.g.copilot_enabled ~= 0 -- what :Copilot enable/disable sets; unset = on
					vim.cmd("Copilot " .. (on and "disable" or "enable"))
					vim.notify("Copilot inline hints " .. (on and "off" or "on"))
				end,
				desc = "Toggle Copilot inline hints",
			},
		},
	},

	-- Claude Code over the IDE protocol: sees the open file/selection, edits arrive as diffs (ADR 0013).
	-- A claude already running in a tmux pane can attach with /ide.
	{
		"coder/claudecode.nvim",
		dependencies = { "folke/snacks.nvim" },
		cmd = { "ClaudeCode", "ClaudeCodeFocus", "ClaudeCodeSend", "ClaudeCodeAdd", "ClaudeCodeStatus" },
		opts = {
			focus_after_send = true, -- after sending code, type the request straight away
			terminal = {
				snacks_win_opts = {
					keys = {
						-- Esc belongs to Claude (its vim mode, double-Esc rewind): no Snacks double-Esc to Normal.
						term_normal = false,
						-- Alt-q: Normal mode on Claude's output (j/k, gg/G, / search, y); i or a goes back.
						-- A function: Snacks reads a string here as one of its action names.
						claude_normal = {
							"<A-q>",
							function()
								vim.cmd.stopinsert()
							end,
							mode = "t",
							desc = "Claude: Normal mode (scroll)",
						},
					},
				},
			},
		},
		config = function(_, opts)
			require("claudecode").setup(opts)
			-- Claude Code drops the line of an empty (cursor-only) selection and keeps just the file name,
			-- so report the cursor's whole line as a one-line selection: Claude sees file + line number.
			local sel = require("claudecode.selection")
			if type(sel.get_cursor_position) ~= "function" then
				return vim.notify("claudecode: get_cursor_position is gone, cursor line not sent", vim.log.levels.WARN)
			end
			local privacy = require("config.privacy")
			privacy.guard_selection(sel)
			local cursor_only = sel.get_cursor_position
			sel.get_cursor_position = function(winid)
				local s = cursor_only(winid)
				if privacy.sensitive(s.filePath) then return s end
				local buf = winid and vim.api.nvim_win_get_buf(winid) or vim.api.nvim_get_current_buf()
				local row = s.selection.start.line
				local line = vim.api.nvim_buf_get_lines(buf, row, row + 1, false)[1] or ""
				if line:match("%S") then -- a blank line has nothing to show: keep the file-only report
					s.text = line
					s.selection = { start = { line = row, character = 0 }, ["end"] = { line = row, character = #line }, isEmpty = false }
				end
				return s
			end

			-- The plugin reports the cursor only when it moves, and never again when Claude connects: \ac reports it
			-- before Claude is listening, so Claude has nothing until you move. Re-send it on each new connection,
			-- after the same delay the plugin gives its queued @ mentions.
			local main = require("claudecode")
			local flush = main.process_mention_queue
			if type(flush) ~= "function" then
				return vim.notify("claudecode: process_mention_queue is gone, position not sent on connect", vim.log.levels.WARN)
			end
			main.process_mention_queue = function(new_connection)
				flush(new_connection)
				if not new_connection then
					return
				end
				vim.defer_fn(function()
					local s = sel.get_latest_selection()
					-- nothing reported yet, or only a nameless buffer (dashboard, scratch): use the file window you came from
					if not s or vim.fn.filereadable(s.filePath) == 0 then
						s = nil
						local wins = { vim.fn.win_getid(vim.fn.winnr("#")) }
						vim.list_extend(wins, vim.api.nvim_tabpage_list_wins(0))
						for _, w in ipairs(wins) do
							local b = w ~= 0 and vim.api.nvim_win_is_valid(w) and vim.api.nvim_win_get_buf(w)
							if b and vim.bo[b].buftype == "" and vim.api.nvim_buf_get_name(b) ~= "" then
								s = sel.get_cursor_position(w)
								sel.state.latest_selection = s
								break
							end
						end
					end
					if s then
						sel.send_selection_update(s)
					end
				end, main.state.config.connection_wait_delay)
			end
		end,
		keys = {
			{ "<leader>ac", "<cmd>ClaudeCode<cr>", desc = "Toggle Claude" },
			{ "<leader>af", "<cmd>ClaudeCodeFocus<cr>", desc = "Focus Claude" },
			{ "<leader>ar", "<cmd>ClaudeCode --resume<cr>", desc = "Resume Claude session" },
			{ "<leader>am", "<cmd>ClaudeCodeSelectModel<cr>", desc = "Claude model" },
			{ "<leader>ab", "<cmd>ClaudeCodeAdd %<cr>", desc = "Add buffer to Claude" },
			{ "<leader>as", "<cmd>ClaudeCodeSend<cr>", mode = "v", desc = "Send selection to Claude" },
			{ "<leader>as", "<cmd>ClaudeCodeTreeAdd<cr>", ft = "oil", desc = "Add file to Claude" },
			{
				"<leader>ak",
				-- Cmd+K style: ask about the cursor line / selection without leaving the buffer.
				-- Typed as "@file#Lx-y <request>" into Claude's prompt, so the answer (or diff) comes in the split.
				function()
					local a, b = vim.fn.line("v"), vim.fn.line(".") -- outside visual mode both are the cursor line
					if a > b then
						a, b = b, a
					end
					local file = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":.")
					vim.cmd("normal! \27")
					if file == "" or vim.bo.buftype ~= "" then
						return vim.notify("Claude: not a file", vim.log.levels.WARN)
					end
					vim.ui.input({ prompt = ("Claude (%s:%d-%d): "):format(vim.fn.fnamemodify(file, ":t"), a, b) }, function(ask)
						if not ask or ask == "" then
							return
						end
						local msg = ("@%s#L%d%s %s"):format(file, a, a == b and "" or "-" .. b, ask)
						local cc, term = require("claudecode"), require("claudecode.terminal")
						if not cc.is_claude_connected() then
							term.open() -- start Claude, send once it has connected and settled (30 s max)
						end
						local tries = 0
						local function send()
							if cc.is_claude_connected() then
								return vim.defer_fn(function()
									term.send_to_terminal(msg, { focus = true })
								end, tries > 0 and cc.state.config.connection_wait_delay or 0)
							end
							tries = tries + 1
							if tries > 60 then
								return vim.notify("Claude didn't connect, request not sent", vim.log.levels.WARN)
							end
							vim.defer_fn(send, 500)
						end
						send()
					end)
				end,
				mode = { "n", "x" },
				desc = "Ask Claude about line/selection",
			},
			{ "<leader>aa", "<cmd>ClaudeCodeDiffAccept<cr>", desc = "Accept Claude diff" },
			{ "<leader>ad", "<cmd>ClaudeCodeDiffDeny<cr>", desc = "Reject Claude diff" },
		},
	},
}
