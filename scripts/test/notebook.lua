-- \jn (lua/config/notebook.lua): move on only once the cell is with the kernel. molten is stubbed.
local nb = dofile("lua/config/notebook.lua") -- this checkout's, not the live config's
local lazy, select, notify, host = package.loaded.lazy, vim.ui.select, vim.notify, vim.g.python3_host_prog
local running, sent, pick
package.loaded.lazy = setmetatable({ load = function() end }, { __index = lazy })
vim.notify = function(msg, ...)
	for _, ours in ipairs({ "Not run", "Notebook support", "%[Molten%]" }) do
		if msg:match("^" .. ours) then return end
	end
	return notify(msg, ...)
end
vim.ui.select = function(items, _, cb) cb(pick(items)) end
rawset(vim.fn, "MoltenRunningKernels", function() return running end)
rawset(vim.fn, "MoltenAvailableKernels", function() return { "k1", "k2" } end)
rawset(vim.fn, "MoltenEvaluateRange", function(...) sent[#sent + 1] = { ... } end)
local init = function(a) running = { a.args } end

-- cursor on the last code cell unless `at` says otherwise; returns lines, cursor line, cells sent
local function press(advance, kernels, choose, at)
	vim.cmd("enew!")
	vim.api.nvim_buf_create_user_command(0, "MoltenInit", function(a) init(a) end, { nargs = "*" })
	vim.bo.filetype = "python"
	vim.api.nvim_buf_set_lines(0, 0, -1, false, { "# %% [markdown]", "# text", "# %%", "a = 1" })
	vim.api.nvim_win_set_cursor(0, { at or 4, 0 })
	vim.bo.modified = false
	running, sent, pick = kernels, {}, choose or function() end
	nb.run_cell(advance)
	return vim.api.nvim_buf_line_count(0), vim.fn.line("."), #sent, vim.bo.modified
end
local function is(name, want, ...)
	assert(vim.deep_equal(want, { ... }), ("notebook %s: want %s, got %s"):format(name, vim.inspect(want), vim.inspect({ ... })))
end

local ok, err = pcall(function()
	vim.g.python3_host_prog = nil
	is("no support", { 4, 4, 0, false }, press(true, {}))
	vim.g.python3_host_prog = "python3"
	is("kernel picker cancelled", { 4, 4, 0, false }, press(true, {}))
	is("kernel picked", { 7, 7, 1, true }, press(true, {}, function(k) return k[1] end))
	is("kernel running", { 7, 7, 1, true }, press(true, { "k1" }))
	is("run in place", { 4, 4, 1, false }, press(false, { "k1" }))
	is("two kernels, cancelled", { 4, 4, 0, false }, press(true, { "k1", "k2" }))
	is("two kernels", { 7, 7, 1, true }, press(true, { "k1", "k2" }, function(k) return k[2] end))
	assert(sent[1][1] == "k2", "notebook: wrong kernel")
	init = function() end
	is("kernel didn't start", { 4, 4, 0, false }, press(true, {}, function(k) return k[1] end))
	rawset(vim.fn, "MoltenEvaluateRange", function()
		vim.schedule(function() vim.notify("[Molten] Cannot delete a running cell.", vim.log.levels.WARN) end)
	end)
	is("cell still running", { 4, 4, 0, false }, press(true, { "k1" }))
	is("markdown cell", { 4, 4, 0, false }, press(true, {}, nil, 1))
	is("edited meanwhile", { 5, 4, 0, true }, press(true, { "k1", "k2" }, function(k)
		vim.api.nvim_buf_set_lines(0, 0, 0, false, { "# new" })
		vim.api.nvim_win_set_cursor(0, { 4, 0 })
		return k[1]
	end))
end)
for _, f in ipairs({ "RunningKernels", "AvailableKernels", "EvaluateRange" }) do rawset(vim.fn, "Molten" .. f, nil) end
package.loaded.lazy, vim.ui.select, vim.notify, vim.g.python3_host_prog = lazy, select, notify, host
vim.cmd("enew!")
if not ok then error(err, 0) end
