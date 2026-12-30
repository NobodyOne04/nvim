-- Editing keys and commands in the first file of their kind.
local dir = vim.fn.resolve(vim.fn.tempname())
vim.fn.mkdir(dir, "p")
local function edit(name, lines)
	vim.fn.writefile(lines, dir .. "/" .. name)
	vim.cmd.edit(vim.fn.fnameescape(dir .. "/" .. name))
end
local conform = require("conform")
local format = conform.format

local ok, err = pcall(function()
	edit("Makefile", { "all:", "\techo hi" })
	vim.cmd("normal! gg=G")
	assert(vim.fn.getline(2) == "\techo hi", "gg=G took the tab of a Makefile recipe")
	edit("indent.py", { "def f():", "return 1" })
	assert(vim.bo.indentexpr:find("nvim-treesitter", 1, true), "Python lost its treesitter indent")

	local function gd_after_attach()
		vim.api.nvim_exec_autocmds("LspAttach", { group = "archminimal-lsp", buffer = 0, data = { client_id = 0 } })
		return vim.fn.maparg("gd", "n", false, true).desc
	end
	assert(gd_after_attach() == "Go to definition", "no gd with a language server")
	edit("0001-a.adr", { "# 1. A" })
	assert(gd_after_attach() == "Go to linked ADR", "a language server took gd in an ADR")

	local range
	conform.format = function(opts) range = opts.range end
	edit("range.lua", { "a", "bb", "ccc" })
	vim.cmd("2,3Format")
	assert(vim.deep_equal(range, { start = { 2, 0 }, ["end"] = { 3, 3 } }), ":2,3Format formats " .. vim.inspect(range))
	vim.cmd("Format")
	assert(range == nil, ":Format formats only a range")

	-- pytest runs in the project, not where nvim was started
	vim.fn.writefile({}, dir .. "/pyproject.toml")
	local python = vim.iter(require("neotest.config").adapters):find(function(a) return a.name == "neotest-python" end)
	local path = dir .. "/test_a.py"
	vim.fn.writefile({ "def test_a(): pass" }, path)
	local tree = require("neotest.types").Tree.from_list({ { id = path, type = "file", path = path, name = "test_a.py" } }, function(pos) return pos.id end)
	local done, spec
	require("nio").run(function() return python.build_spec({ tree = tree }) end, function(_, res) done, spec = true, res end)
	vim.wait(20000, function() return done end)
	assert(type(spec) == "table" and spec.cwd == dir, "pytest runs in " .. vim.inspect(type(spec) == "table" and spec.cwd or spec))

	-- Copilot starts on the first insert of the first file, in a fresh nvim. Its client is a stand-in.
	vim.fn.writefile(vim.split([[
		local root = require("lazy.core.config").plugins["copilot.vim"].dir
		vim.opt.rtp:append(root)
		vim.cmd.source(root .. "/autoload/copilot/client.vim")
		vim.g.starts = 0
		vim.cmd("function! copilot#client#New(...) abort\nlet g:starts += 1\nreturn {'id': -1, 'startup_error': 'stand-in'}\nendfunction")
		vim.api.nvim_create_autocmd("VimEnter", { callback = vim.schedule_wrap(function()
			local before = vim.g.starts
			vim.api.nvim_feedkeys(vim.keycode("ix<Esc>"), "tx", false)
			vim.wait(3000, function() return vim.g.starts > 0 end)
			io.stderr:write(before .. " " .. vim.g.starts)
			vim.cmd("qa!")
		end) })]], "\n"), dir .. "/copilot.lua")
	local out = vim.system({ vim.v.progpath, "--headless", dir .. "/range.lua", "-c", "luafile " .. dir .. "/copilot.lua" }, { text = true }):wait(20000)
	assert(out.stderr:match("0 1$"), "Copilot client starts before and after the first insert: " .. out.stderr)
end)
conform.format = format
vim.cmd("enew!")
vim.fn.delete(dir, "rf")
if not ok then error("editing: " .. err, 0) end
