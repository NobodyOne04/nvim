-- The yank history doesn't outlive nvim and holds nothing copied in other apps. In fresh nvims with their own shada.
local dir = vim.fn.resolve(vim.fn.tempname())
vim.fn.mkdir(dir, "p")
vim.fn.writefile({ "from a file" }, dir .. "/a.txt")
-- a stand-in for the system clipboard, holding text from another app
vim.fn.writefile(vim.split([[
	local text = { { "from another app" }, "v" }
	local function copy(lines, kind) text = { lines, kind } end
	local function paste() return text end
	vim.g.clipboard = { name = "stand-in", copy = { ["+"] = copy, ["*"] = copy }, paste = { ["+"] = paste, ["*"] = paste } }]], "\n"), dir .. "/clipboard.lua")

-- runs lua after startup, with shada loaded; returns what it wrote
local function nvim(lua)
	vim.fn.writefile(vim.split([[
		vim.api.nvim_create_autocmd("VimEnter", { callback = vim.schedule_wrap(function()
			local ok, err = pcall(function()
				require("lazy").load({ plugins = { "yanky.nvim" } })
				local function history() return vim.tbl_map(function(e) return vim.trim(e.regcontents) end, require("yanky.history").all()) end
				]] .. lua .. [[

			end)
			if not ok then io.stderr:write(err) end
			vim.cmd(ok and "qa!" or "cquit 1")
		end) })]], "\n"), dir .. "/run.lua")
	local out = vim.system({ vim.v.progpath, "--headless", "-i", dir .. "/test.shada", "--cmd", "luafile " .. dir .. "/clipboard.lua",
		dir .. "/a.txt", "-c", "luafile " .. dir .. "/run.lua" }, { text = true }):wait(20000)
	assert(out.code == 0, "yank-history: " .. out.stderr)
end

local ok, err = pcall(function()
	nvim([[vim.g.YANKY_HISTORY = { { regcontents = "saved before", regtype = "v" } } ]])
	nvim([[
		assert(#history() == 0, "starts with " .. vim.inspect(history()))
		vim.api.nvim_exec_autocmds("FocusLost", {})
		vim.wait(700)
		vim.fn.setreg("+", "copied while away")
		vim.api.nvim_exec_autocmds("FocusGained", {})
		vim.cmd("normal yy")
		assert(vim.deep_equal(history(), { "from a file" }), "after a yank: " .. vim.inspect(history()))
		vim.cmd("normal p")
		assert(vim.fn.getline(2) == "from a file", "p pasted " .. vim.fn.getline(2))]])
	nvim([[
		assert(#history() == 0, "after a restart: " .. vim.inspect(history()))
		assert(#(vim.g.YANKY_HISTORY or {}) == 0, "the saved history is still on disk")
		for i = 1, 9 do assert(vim.fn.getreg(i) == "", "register " .. i .. " kept " .. vim.fn.getreg(i)) end]])
end)
vim.fn.delete(dir, "rf")
if not ok then error(err, 0) end
