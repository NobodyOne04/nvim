-- Ruff works only where a project configures it, next to Pyright; \cf picks one formatter per project.
local dir = vim.fn.resolve(vim.fn.tempname())
local function write(file, lines)
	vim.fn.mkdir(vim.fs.dirname(dir .. "/" .. file), "p")
	vim.fn.writefile(lines, dir .. "/" .. file)
end
local code = { "import sys", "import os", "", "print(os.name)", "x  =  1" }

local function clients(buf)
	return table.concat(vim.tbl_filter(function(name) return #vim.lsp.get_clients({ bufnr = buf, name = name }) > 0 end, { "pyright", "ruff" }), " ")
end

local function formatter()
	return table.concat(vim.tbl_map(function(f) return f.name end, require("conform").list_formatters_to_run(0)), " ")
end

local function check(file, servers, format)
	vim.cmd.edit(vim.fn.fnameescape(dir .. "/" .. file))
	local buf = vim.api.nvim_get_current_buf()
	vim.wait(20000, function() return clients(buf) == servers end)
	if not servers:find("ruff") then vim.wait(1000) end -- long enough for one that shouldn't start
	assert(clients(buf) == servers, file .. " has the servers " .. clients(buf) .. ", not " .. servers)
	assert(formatter() == format, file .. " formats with " .. formatter() .. ", not " .. format)
	return buf
end

local executable, notify = vim.fn.executable, vim.notify
local ok, err = pcall(function()
	write("table/pyproject.toml", { "[project]", 'name = "a"', "[tool.ruff.lint]", 'select = ["F", "I"]' })
	write("table/pkg/a.py", code)
	write("file/ruff.toml", { "line-length = 100" })
	write("file/a.py", code)
	write("both/pyproject.toml", { "[tool.black]", "[tool.ruff]" })
	write("both/a.py", code)
	write("none/pyproject.toml", { "[project]", 'name = "b"', "# [tool.ruff]", "[tool.ruffian]" })
	write("none/.git/HEAD", { "" })
	write("none/a.py", code)
	-- a notebook inside a Ruff project; its text is what matters here, not jupytext
	write("table/n.ipynb", { "" })

	check("none/a.py", "pyright", "black")
	check("file/a.py", "pyright ruff", "ruff_format")
	check("both/a.py", "pyright ruff", "black")
	vim.wait(1500) -- servers may add abilities after they attach
	-- black missing: no silent switch to Ruff's own formatter through the server
	for _, c in ipairs(vim.lsp.get_clients({ bufnr = 0, method = "textDocument/formatting" })) do error(c.name .. " formats Python") end

	local buf = check("table/pkg/a.py", "pyright ruff", "ruff_format")
	local function rules()
		return vim.iter(vim.diagnostic.get(buf)):filter(function(d) return d.source == "Ruff" end):map(function(d) return d.code end):totable()
	end
	assert(vim.wait(20000, function() return vim.tbl_contains(rules(), "F401") and vim.tbl_contains(rules(), "I001") end), "no Ruff findings")
	local hover = vim.lsp.get_clients({ bufnr = buf, method = "textDocument/hover" })
	assert(#hover == 1 and hover[1].name == "pyright", "K asks " .. #hover .. " servers")

	local function first() return vim.fn.getline(1) end
	vim.lsp.buf.code_action({ context = { only = { "source.organizeImports.ruff" }, diagnostics = {} }, apply = true })
	assert(vim.wait(10000, function() return first() == "import os" end), "imports not sorted: " .. first())
	vim.lsp.buf.code_action({ context = { only = { "source.fixAll.ruff" }, diagnostics = {} }, apply = true })
	assert(vim.wait(10000, function() return vim.fn.search("import sys", "nw") == 0 end), "the unused import is still there")
	local failed
	require("conform").format({ async = false, timeout_ms = 10000, lsp_format = "never" }, function(e) failed = e end)
	assert(not failed and vim.fn.getline("$") == "x = 1", "ruff_format: " .. tostring(failed) .. " " .. vim.fn.getline("$"))

	vim.cmd("enew!")
	vim.api.nvim_buf_set_name(0, dir .. "/table/n.ipynb")
	vim.api.nvim_buf_set_lines(0, 0, -1, false, { "# %%", "x  =  1" })
	require("conform").format({ async = false, timeout_ms = 10000, lsp_format = "never", formatters = { "ruff_format" } }, function(e) failed = e end)
	assert(not failed and vim.fn.getline("$") == "x = 1", "notebook: " .. tostring(failed) .. " " .. vim.fn.getline("$"))

	-- Ruff not installed: say so
	vim.cmd.edit(vim.fn.fnameescape(dir .. "/file/a.py"))
	local said
	vim.notify = function(msg) said = msg end
	vim.fn.executable = function(name) return name == "ruff" and 0 or executable(name) end
	require("conform").list_formatters(0)
	assert(said and said:find("make lsp"), "no word that Ruff is missing")
end)
vim.fn.executable, vim.notify = executable, notify
for _, b in ipairs(vim.api.nvim_list_bufs()) do
	if vim.startswith(vim.api.nvim_buf_get_name(b), dir) then vim.api.nvim_buf_delete(b, { force = true }) end
end
vim.fn.delete(dir, "rf")
if not ok then error("ruff: " .. err, 0) end
