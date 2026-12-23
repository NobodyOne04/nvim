-- Smoke-test real projects. An initialized client alone does not prove diagnostics work.
local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
local function write(file, lines)
	assert(vim.fn.writefile(lines, dir .. "/" .. file) == 0)
end

local function check(file, server, line, formatted)
	vim.cmd.edit(vim.fn.fnameescape(dir .. "/" .. file))
	local buf = vim.api.nvim_get_current_buf()
	local client
	local ready = vim.wait(30000, function()
		client = vim.lsp.get_clients({ bufnr = buf, name = server })[1]
		if not client then return false end
		-- Pull diagnostics may use a server-specific identifier.
		for _, diagnostic in ipairs(vim.diagnostic.get(buf, { severity = vim.diagnostic.severity.ERROR })) do
			if diagnostic.lnum == line then return true end
		end
		return false
	end, 100)
	assert(client, server .. " did not attach to " .. file .. " (run make lsp)")
	assert(ready, server .. " did not flag the type error in " .. file)

	local failure, edited
	require("conform").format({ bufnr = buf, async = false, timeout_ms = 10000, lsp_format = "never" },
		function(err, changed) failure, edited = err, changed end)
	assert(not failure and edited, file .. " formatter failed: " .. tostring(failure))
	assert(vim.api.nvim_buf_get_lines(buf, line, line + 1, false)[1] == formatted, file .. " unexpected format")
	vim.cmd("bwipeout!")
end

local ok, err = pcall(function()
	write("pyproject.toml", { "[tool.pyright]", 'typeCheckingMode = "basic"' })
	write("test.py", { 'x:int="wrong"' })
	write("go.mod", { "module example.test/smoke", "", "go 1.22" })
	write("main.go", { "package main", "", 'var x int="wrong"', "", "func main() {}" })
	check("test.py", "pyright", 0, 'x: int = "wrong"')
	check("main.go", "gopls", 2, 'var x int = "wrong"')
end)
vim.fn.delete(dir, "rf")
assert(ok, err)
