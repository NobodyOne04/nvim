-- \cj splits, the formatter keeps the split, \cj joins back to the same text.
local dir = vim.fn.resolve(vim.fn.tempname())
vim.fn.mkdir(dir, "p")
local function text() return table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n") end
local function press(keys) vim.api.nvim_feedkeys(vim.keycode(keys), "mx", false) end

-- the cursor goes on `at`; `formatter` false: not run
local function check(name, lines, at, split, formatter)
	vim.fn.writefile(lines, dir .. "/" .. name)
	vim.cmd.edit(vim.fn.fnameescape(dir .. "/" .. name))
	local before = text()
	assert(vim.fn.search(at, "cw") > 0)
	press("<leader>cj")
	assert(text() == split, name .. " split into:\n" .. text())
	if formatter then
		local failed
		require("conform").format({ async = false, timeout_ms = 10000, lsp_format = "never", formatters = { formatter } }, function(e) failed = e end)
		assert(not failed, name .. ": " .. tostring(failed))
		assert(text() == split, formatter .. " changed the split to:\n" .. text())
	end
	press("<leader>cj")
	assert(text() == before, name .. " joined into:\n" .. text())
end

local ok, err = pcall(function()
	check("call.py", { "x = f(a, b=[1, 2])" }, "a, b", "x = f(\n    a,\n    b=[1, 2],\n)", "black")
	check("star.py", { "x = f(*a, **k)" }, "a, ", "x = f(\n    *a,\n    **k,\n)", "black")
	check("tuple.py", { "x = (a,)" }, "a,", "x = (\n    a,\n)", false) -- black joins a one-item tuple whatever the comma
	check("main.go", { "package m", "", "var x = T{A: 1, B: 2}" }, "A: 1", "package m\n\nvar x = T{\n\tA: 1,\n\tB: 2,\n}", "gofmt")
	check("a.lua", { "local t = { a = 1, b = 2 }" }, "a = 1", "local t = {\n    a = 1,\n    b = 2,\n}", false) -- StyLua isn't in CI

	-- a comma after a generator argument is a syntax error
	vim.fn.writefile({ "x = f(i for i in y)" }, dir .. "/gen.py")
	vim.cmd.edit(vim.fn.fnameescape(dir .. "/gen.py"))
	vim.fn.search("for", "cw")
	press("<leader>cj")
	assert(not text():find(","), "a comma after a generator: " .. text())

	-- . repeats it on another line
	vim.fn.writefile({ "f(a, b)", "g(c, d)" }, dir .. "/dot.py")
	vim.cmd.edit(vim.fn.fnameescape(dir .. "/dot.py"))
	vim.fn.search("c, d", "cw")
	press("<leader>cj")
	vim.fn.search("a, b", "cw")
	press(".")
	assert(text() == "f(\n    a,\n    b,\n)\ng(\n    c,\n    d,\n)", ". gave:\n" .. text())
end)
vim.wait(200) -- servers still look up the files' roots
for _, b in ipairs(vim.api.nvim_list_bufs()) do
	if vim.startswith(vim.api.nvim_buf_get_name(b), dir) then vim.api.nvim_buf_delete(b, { force = true }) end
end
vim.fn.delete(dir, "rf")
if not ok then error("split-join: " .. err, 0) end
