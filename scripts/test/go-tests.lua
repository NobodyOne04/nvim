-- A Go folder run covers the whole module, and never stands in for a module inside it (ADR 0019)
local dir = vim.fn.resolve(vim.fn.tempname())
local function write(path, lines)
	vim.fn.mkdir(vim.fs.dirname(dir .. path), "p")
	vim.fn.writefile(lines, dir .. path)
end
write("/go.mod", { "module example.com/m", "", "go 1.21" })
write("/pkg/a/a_test.go", { "package a" })
write("/sub/go.mod", { "module example.com/sub", "", "go 1.21" })
write("/sub/b_test.go", { "package b" })
write("/_old/c_test.go", { "package c" })

local go = vim.iter(require("neotest.config").adapters):find(function(a) return a.name == "neotest-golang" end)
-- the command for a run of the whole folder; false: file by file
local function command(...)
	local list = { { id = dir, type = "dir", path = dir, name = "m" } }
	for _, path in ipairs({ ... }) do
		list[#list + 1] = { { id = dir .. path, type = "file", path = dir .. path, name = path } }
	end
	local tree = require("neotest.types").Tree.from_list(list, function(pos) return pos.id end)
	local done, spec
	require("nio").run(function() return go.build_spec({ tree = tree }) end, function(ok, res)
		done = true
		if ok then spec = res else spec = tostring(res) end
	end)
	vim.wait(20000, function() return done end)
	if not spec then return false end
	return type(spec) == "table" and spec.command or spec
end
local whole, nested, only_nested = command("/pkg/a/a_test.go"), command("/pkg/a/a_test.go", "/sub/b_test.go"), command("/sub/b_test.go")

local found, bare = {}, vim.fn.resolve(vim.fn.tempname()) .. "/d_test.go" -- no go.mod above it
require("nio").run(function()
	found = { module = go.is_test_file(dir .. "/sub/b_test.go"), bare = go.is_test_file(bare), old = go.filter_dir("_old", "_old", dir) }
end)
vim.wait(5000, function() return found.module ~= nil end)
local root, no_root = go.root(dir .. "/pkg/a"), go.root(vim.fs.dirname(dir))

vim.fn.delete(dir, "rf")
assert(found.module and not found.bare and not found.old, "go-tests: wrong test files: " .. vim.inspect(found))
assert(root == dir and no_root == nil, "go-tests: roots " .. vim.inspect({ root, no_root }))
assert(type(whole) == "table" and vim.tbl_contains(whole, "./..."), "go-tests: whole module ran " .. vim.inspect(whole))
assert(nested == false and only_nested == false, "go-tests: a nested module ran with the outer one: " .. vim.inspect({ nested, only_nested }))
