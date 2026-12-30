-- Opening and saving .ipynb files, in a fresh nvim: this one has every plugin loaded already.
-- The jupytext CLI is a stand-in that fails when $JUPYTEXT_FAILS is set.
local dir = vim.fn.resolve(vim.fn.tempname())
vim.fn.mkdir(dir .. "/bin", "p")
vim.fn.writefile({
	"#!/bin/sh",
	'[ -z "$JUPYTEXT_FAILS" ] || exit 1',
	'for arg; do case "$arg" in --output=*) out=${arg#--output=} ;; --to=auto*) exit 1 ;; esac; done',
	'case "$out" in *.ipynb) echo saved > "$out" ;; *) echo "x = 1" > "$out" ;; esac',
}, dir .. "/bin/jupytext")
vim.uv.fs_chmod(dir .. "/bin/jupytext", 493) -- 0755

local function nvim(name, notebook, fails, lua)
	local file = dir .. "/" .. name .. ".ipynb"
	vim.fn.writefile({ notebook }, file)
	vim.fn.writefile(vim.split(lua, "\n"), dir .. "/test.lua")
	local out = vim.system({ vim.v.progpath, "--headless", file, "-c", "luafile " .. dir .. "/test.lua", "-c", "qa!" }, {
		env = { PATH = dir .. "/bin:" .. vim.env.PATH, JUPYTEXT_FAILS = fails and "1" or "" },
		text = true,
	}):wait(20000)
	assert(out.code == 0, ("notebook-files, %s: %s"):format(name, out.stderr))
	return vim.fn.readfile(file)[1]
end

-- lua run in the fresh nvim: a failed assert must end it with an error code
local function checks(body) return "local ok, err = pcall(function()\n" .. body .. "\nend)\nif not ok then io.stderr:write(err) vim.cmd('cquit 1') end" end

local python = '{"metadata":{"kernelspec":{"name":"python3","language":"python"}}}'
local ok, err = pcall(function()
	local saved = nvim("saves", python, false, checks([[
		assert(vim.bo.filetype == "python" and vim.fn.getline(1) == "x = 1", "not opened as Python")
		assert(require("lazy.core.config").plugins["mason-lspconfig.nvim"]._.loaded, "language servers not set up")
		vim.fn.setline(1, "x = 2")
		vim.cmd("write")
		assert(not vim.bo.modified, "still modified after a save")]]))
	assert(saved == "saved", "notebook-files: the save didn't reach the notebook")

	local kept = nvim("save fails", python, false, checks([[
		vim.fn.setline(1, "x = 2")
		vim.env.JUPYTEXT_FAILS = "1"
		local exported
		vim.api.nvim_create_autocmd("BufWritePost", { pattern = "*.ipynb", callback = function() exported = true end })
		for _, cmd in ipairs({ "write", "wq", "xit", "wqa", "quit" }) do
			assert(not pcall(vim.cmd, cmd), cmd .. " reported no error")
			assert(vim.bo.modified and vim.fn.getline(1) == "x = 2", cmd .. " dropped the edit")
		end
		assert(not exported, "outputs exported after a failed save")]]))
	assert(kept == python, "notebook-files: a failed save changed the notebook")

	nvim("no metadata", '{"metadata":{}}', false, checks([[
		assert(vim.bo.filetype == "python" and vim.fn.getline(1) == "x = 1", "not opened as Python")]]))

	for name, case in pairs({ ["not json"] = { "oops" }, ["other language"] = { '{"metadata":{"language_info":{"name":"scala"}}}' }, ["no jupytext"] = { python, true } }) do
		local text = nvim(name, case[1], case[2], checks([[
			assert(vim.bo.filetype == "json", "not opened as raw JSON")
			vim.cmd("undo")
			vim.cmd("write!")]]))
		assert(text == case[1], "notebook-files: " .. name .. ": :w changed the notebook")
	end
end)
vim.fn.delete(dir, "rf")
if not ok then error(err, 0) end
