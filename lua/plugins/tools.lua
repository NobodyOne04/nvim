-- Databases, REPL, remote editing, debugging, tests. All load only when used.

-- what marks a Python project's folder, for finding its tests and its virtualenv
local python_root = { "pyproject.toml", "setup.cfg", "setup.py", "pytest.ini", "tox.ini", "mypy.ini", ".venv", "venv", ".git" }

-- The project's venv first: neotest-python prefers $VIRTUAL_ENV, which is the project nvim was started from.
-- Without one, the adapter decides: $VIRTUAL_ENV, pipenv, poetry, uv, python3.
local function project_python(root)
	for _, venv in ipairs({ ".venv", "venv" }) do
		local python = vim.fs.joinpath(root, venv, "bin", "python")
		if vim.uv.fs_access(python, "X") then return { python } end
	end
	return require("neotest-python.base").get_python_command(root)
end

local function run_tests(target)
	local file = vim.api.nvim_buf_get_name(0)
	require("neotest").run.run(target)
	-- only when asked to run, not while neotest looks for tests: this starts the project's python
	require("nio").run(function()
		local base = require("neotest-python.base")
		local python = project_python(base.get_root(file) or vim.uv.cwd())
		-- without nvim's folder on the path: a pytest.py there would answer for the project
		local code = 'import sys; sys.path = [p for p in sys.path if p]; from importlib.util import find_spec; sys.exit(not find_spec("pytest"))'
		if require("neotest.lib").process.run(vim.list_extend(vim.list_slice(python), { "-c", code })) == 0 then return end
		vim.schedule(function()
			vim.notify("pytest isn't installed in " .. table.concat(python, " "), vim.log.levels.ERROR, { title = "Tests" })
		end)
	end)
end

return {
	{
		"tpope/vim-dadbod",
		cmd = { "DB", "DBUI", "DBUIToggle", "DBUIAddConnection" },
		dependencies = {
			"kristijanhusak/vim-dadbod-ui",
			{ "kristijanhusak/vim-dadbod-completion", ft = { "sql", "mysql", "plsql" } },
		},
		keys = { { "<leader>db", "<cmd>DBUIToggle<CR>", desc = "Database UI" } },
		init = function()
			vim.g.db_ui_auto_execute_table_helpers = 1
		end,
	},

	{
		"Vigemus/iron.nvim",
		cmd = { "IronRepl", "IronRestart", "IronFocus", "IronHide" },
		keys = {
			{ "<leader>sc", mode = { "n", "x" }, desc = "Send to REPL" },
			{ "<leader>sf", desc = "Send file" },
			{ "<leader>sl", desc = "Send line" },
			{ "<leader>s<cr>", desc = "Send <CR>" },
			{ "<leader>s<space>", desc = "Interrupt" },
			{ "<leader>sq", desc = "Quit REPL" },
			{ "<leader>cl", desc = "Clear REPL" },
		},
		config = function()
			require("iron.core").setup({
				config = {
					-- ipython when installed (a project venv or uv tool), else the plain REPL
					repl_definition = { python = { command = vim.fn.executable("ipython") == 1 and { "ipython", "--no-autoindent" } or { "python3" } } },
					repl_open_cmd = "vertical botright 60 split",
				},
				keymaps = {
					send_motion = "<leader>sc",
					visual_send = "<leader>sc",
					send_file = "<leader>sf",
					send_line = "<leader>sl",
					cr = "<leader>s<cr>",
					interrupt = "<leader>s<space>",
					exit = "<leader>sq",
					clear = "<leader>cl",
				},
				highlight = { italic = true },
				ignore_blank_lines = true,
			})
		end,
	},

	{
		"chipsenkbeil/distant.nvim",
		cmd = { "DistantLaunch", "DistantConnect", "DistantOpen", "DistantInstall", "DistantShell" },
		config = function() require("distant"):setup() end,
	},

	{
		"rcarriga/nvim-dap-ui",
		dependencies = { "mfussenegger/nvim-dap", "nvim-neotest/nvim-nio" },
		keys = {
			{ "<leader>du", function() require("dapui").toggle() end, desc = "Debug UI" },
			{ "<leader>bp", function() require("dap").toggle_breakpoint() end, desc = "Toggle breakpoint" },
			{ "<F5>", function() require("dap").continue() end, desc = "Debug: continue" },
			{ "<F10>", function() require("dap").step_over() end, desc = "Debug: step over" },
			{ "<F11>", function() require("dap").step_into() end, desc = "Debug: step into" },
			{ "<F12>", function() require("dap").step_out() end, desc = "Debug: step out" },
		},
		config = function()
			local dap, dapui = require("dap"), require("dapui")
			dapui.setup()
			dap.listeners.after.event_initialized["dapui"] = function() dapui.open() end
			dap.listeners.before.event_terminated["dapui"] = function() dapui.close() end
		end,
	},

	-- Go debugging through delve (installed by `make lsp`). F5 picks "Debug", "Debug test", ...
	{
		"leoluz/nvim-dap-go",
		ft = "go",
		dependencies = { "mfussenegger/nvim-dap" },
		keys = {
			{ "<leader>dt", function() require("dap-go").debug_test() end, ft = "go", desc = "Debug Go test under cursor" },
			{ "<leader>dl", function() require("dap-go").debug_last_test() end, ft = "go", desc = "Debug last Go test" },
		},
		opts = {},
	},

	-- Python tests with pytest (ADR 0015), run by the project's own .venv or venv; pytest must be installed there.
	{
		"nvim-neotest/neotest",
		dependencies = {
			"nvim-neotest/neotest-python",
			"nvim-neotest/nvim-nio",
			"nvim-lua/plenary.nvim",
		},
		keys = {
			{ "<leader>Tn", function() run_tests() end, ft = "python", desc = "Run nearest test" },
			{ "<leader>Tf", function() run_tests(vim.fn.expand("%")) end, ft = "python", desc = "Run file tests" },
			{ "<leader>Ta", function() run_tests(vim.fs.root(0, { python_root }) or vim.uv.cwd()) end, ft = "python", desc = "Run all tests (project)" },
			{ "<leader>Ts", function() require("neotest").summary.toggle() end, ft = "python", desc = "Toggle test summary" },
			{ "<leader>To", function() require("neotest").output.open({ enter = true }) end, ft = "python", desc = "Test output" },
		},
		config = function()
			-- the adapter's own list lacks tox.ini and .git: such a project would run in nvim's folder
			require("neotest-python.base").get_root = require("neotest.lib").files.match_root_pattern(unpack(python_root))
			require("neotest").setup({
				adapters = {
					require("neotest-python")({ runner = "pytest", python = project_python }),
				},
				-- match the Nerd Font / Unicode glyphs used in autocmds.lua and lsp.lua
				icons = {
					passed = "",
					failed = "",
					running = "◐",
					skipped = "○",
					unknown = "",
				},
			})
		end,
	},
}
