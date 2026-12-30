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
	require("neotest") -- first: its config loads neotest-python.base, which loads neotest
	local python = require("neotest-python.base").get_python_command(root)
	-- for uv it returns the finished process, not the path that process printed
	return type(python[1]) == "table" and { vim.trim(python[1].stdout) } or python
end

-- A folder can belong to the Go and the Python adapter, and neotest takes either: name the open file's.
local function run_folder(dir)
	local name = vim.bo.filetype == "go" and "neotest-golang" or "neotest-python"
	local file, neotest = vim.api.nvim_buf_get_name(0), require("neotest")
	require("nio").run(function()
		neotest.run.get_tree_from_args({ file }, false) -- starts neotest and the adapter for this file
		for _, id in ipairs(neotest.state.adapter_ids()) do
			local root = id:match("^" .. vim.pesc(name) .. ":(.*)")
			if root and vim.startswith(dir .. "/", root .. "/") then
				-- one at a time: a Go folder can run file by file, and files of a package can share a port
				return neotest.run.run({ dir, adapter = id, concurrent = false })
			end
		end
		vim.schedule(function() vim.notify("no tests found in " .. dir, vim.log.levels.WARN, { title = "Tests" }) end)
	end)
end

-- Go tests (ADR 0019)
local function run_go(target)
	local module = vim.fs.root(0, "go.mod")
	local problem = vim.fn.executable("gotestsum") == 0 and "gotestsum isn't installed: run `make lsp` in the nvim repo"
		or not module and "no go.mod above this file"
	if problem then return vim.notify(problem, vim.log.levels.ERROR, { title = "Tests" }) end
	if target == "all" then return run_folder(module) end
	require("neotest").run.run(target)
end

local function run_tests(target, file)
	if vim.bo.filetype == "go" then return run_go(target) end
	file = file or vim.api.nvim_buf_get_name(0)
	if target == "all" then
		run_folder(vim.fs.root(0, { python_root }) or vim.uv.cwd())
	else
		require("neotest").run.run(target)
	end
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

-- Python debugging (ADR 0018): debugpy from mason runs the adapter, the project's own Python runs the program.
local function debugpy()
	local path = require("config.plugin_dir") .. "/mason/bin/debugpy-adapter"
	if vim.fn.executable(path) == 1 then return path end
	vim.notify("debugpy isn't installed: run `make lsp` in the nvim repo", vim.log.levels.ERROR, { title = "Debug" })
end

local function python_project() return vim.fs.root(0, { python_root }) or vim.uv.cwd() end

-- For every launch that doesn't name a Python, launch.json's too: debugpy would take mason's own.
local function add_python(config, start)
	if config.request ~= "launch" then return start(config) end
	config = vim.tbl_extend("keep", config, { cwd = vim.uv.cwd() }) -- as VS Code does; debugpy takes the program's folder
	if config.python or config.pythonPath then return start(config) end
	-- launch.json can start another project than the open file's, with a path relative to its cwd
	local target = config.program or ""
	if target:sub(1, 1) ~= "/" then target = vim.fs.joinpath(config.cwd, target) end
	local root = vim.fs.root(target, { python_root }) or vim.uv.cwd()
	-- in a task: finding a pipenv, poetry or uv Python starts processes
	require("nio").run(function() return project_python(root) end, function(ok, python)
		vim.schedule(function()
			if not ok or vim.fn.executable(python[1] or "") == 0 then
				return vim.notify("no Python found for " .. root, vim.log.levels.ERROR, { title = "Debug" })
			end
			start(vim.tbl_extend("force", config, { python = python }))
		end)
	end)
end

local last_debugged -- neotest id of the test `\dt` started, for `\dl`
local function debug_test(id)
	if not debugpy() then return end
	run_tests({ id, strategy = "dap", for_dl = true }, id and (id:match("^(.-)::") or id)) -- a whole file's id is its path
end

-- neotest-golang alone gives tests that never ran the result of the others when a folder has no Go files at its top or
-- holds another module. So: `./...` for a whole module, else nothing, and neotest runs each file in its own module.
local function go_adapter()
	local go = require("neotest-golang")({
		runner = "gotestsum", -- with `go test` a passing subtest sometimes shows as failed
		filter_dirs = { ".git", "node_modules", ".venv", "venv", "testdata", "vendor" },
	})
	-- its own lookup searches every folder below for a go.mod, for Python projects too
	go.root = function(dir) return vim.fn.executable("go") == 1 and (vim.fs.root(dir, "go.work") or vim.fs.root(dir, "go.mod")) or nil end
	-- like `go test`: nothing that starts with _, and no file without a module (the adapter would search for one forever)
	local filter_dir, is_test_file = go.filter_dir, go.is_test_file
	go.filter_dir = function(name, ...) return name:sub(1, 1) ~= "_" and filter_dir(name, ...) end
	go.is_test_file = function(path)
		return is_test_file(path) and vim.fs.basename(path):sub(1, 1) ~= "_" and vim.fs.root(path, "go.mod") ~= nil
	end
	local build_spec = go.build_spec
	go.build_spec = function(args)
		require("nio").scheduler() -- the adapter calls vim functions, also right after another run
		local here = args.tree:data()
		if here.type ~= "dir" then return build_spec(args) end
		if not vim.uv.fs_stat(here.path .. "/go.mod") then return end
		for _, node in args.tree:iter_nodes() do
			local at = node:data()
			if at.type == "file" and vim.fs.root(at.path, "go.mod") ~= here.path then return end
		end
		local spec = build_spec(args)
		for i, arg in ipairs(spec and spec.command or {}) do
			if arg:sub(-4) == "/..." then spec.command[i] = "./..." end
		end
		return spec
	end
	return go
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
		"mfussenegger/nvim-dap",
		lazy = true, -- whichever of dap-ui, dap-go and neotest needs it first
		config = function()
			local dap = require("dap")
			dap.adapters.python = function(start)
				local command = debugpy()
				if not command then return end
				start({ type = "executable", command = command, enrich_config = add_python, options = { source_filetype = "python" } })
			end
			dap.adapters.debugpy = dap.adapters.python -- the name newer launch.json files use
			dap.listeners.before.event_debugpySockets["python"] = function() end -- debugpy's own event, nothing to do
			local file = {
				type = "python", request = "launch", name = "File", program = "${file}",
				console = "integratedTerminal", cwd = python_project,
			}
			dap.configurations.python = {
				file,
				vim.tbl_extend("force", file, {
					name = "File with arguments",
					args = function() return require("dap.utils").splitstr(vim.fn.input("Arguments: ")) end,
				}),
			}
		end,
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
	-- Go tests with gotestsum (ADR 0019).
	{
		"nvim-neotest/neotest",
		dependencies = {
			"nvim-neotest/neotest-python",
			{ "fredrikaverpil/neotest-golang", version = "*" },
			"nvim-neotest/nvim-nio",
			"nvim-lua/plenary.nvim",
		},
		keys = {
			{ "<leader>Tn", function() run_tests() end, ft = { "python", "go" }, desc = "Run nearest test" },
			{ "<leader>Tf", function() run_tests(vim.fn.expand("%")) end, ft = { "python", "go" }, desc = "Run file tests" },
			{ "<leader>Ta", function() run_tests("all") end, ft = { "python", "go" }, desc = "Run all tests (project)" },
			{ "<leader>Ts", function() require("neotest").summary.toggle() end, ft = { "python", "go" }, desc = "Toggle test summary" },
			{ "<leader>dt", function() debug_test() end, ft = "python", desc = "Debug Python test under cursor" },
			{
				"<leader>dl",
				function()
					if last_debugged then return debug_test(last_debugged) end
					vim.notify("no test debugged yet", vim.log.levels.WARN, { title = "Debug" })
				end,
				ft = "python",
				desc = "Debug last Python test",
			},
			{ "<leader>To", function() require("neotest").output.open({ enter = true }) end, ft = { "python", "go" }, desc = "Test output" },
		},
		config = function()
			-- the adapter's own list lacks tox.ini and .git: such a project would run in nvim's folder
			require("neotest-python.base").get_root = require("neotest.lib").files.match_root_pattern(unpack(python_root))
			local python = require("neotest-python")({ runner = "pytest", python = project_python })
			local build_spec = python.build_spec
			python.build_spec = function(args)
				local spec = build_spec(args)
				if not spec then return end
				require("nio").scheduler()
				local test = args.tree:data()
				-- the adapter leaves nvim's folder, which can be another project
				spec.cwd = require("neotest-python.base").get_root(test.path) or vim.uv.cwd()
				if args.strategy == "dap" then -- also from the summary (`d`), not only `\dt`
					spec.strategy.cwd = spec.cwd
					if not debugpy() then
						-- neotest would wait for a session that never starts: run the test without debugging
						spec.strategy = function(run, context)
							run.strategy = { width = 120, height = 40 }
							return require("neotest.client.strategies.integrated")(run, context)
						end
						return spec
					end
					require("dapui") -- loads its setup, which opens the panes with the locals
					if args.for_dl then last_debugged = test.id end -- not one debugged from the summary
				end
				return spec
			end
			require("neotest").setup({
				adapters = { python, go_adapter() },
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
