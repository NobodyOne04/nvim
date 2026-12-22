-- \As (lua/config/adr.lua): both ADRs change or neither does, and no edit is lost
local adr = dofile("lua/config/adr.lua") -- this checkout's, not the live config's
local select, notify, said = vim.ui.select, vim.notify, {}
vim.notify = function(msg, level, opts)
	if (opts or {}).title ~= "ADR" then return notify(msg, level, opts) end
	said[#said + 1] = msg
end

local function case(name, during, want)
	local dir = vim.fs.normalize(vim.uv.fs_realpath(vim.fn.fnamemodify(vim.fn.tempname(), ":h"))) .. "/adr-" .. name
	vim.fn.mkdir(dir, "p")
	vim.fn.system({ "git", "init", "-q", dir })
	local file = {}
	for i = 1, 3 do
		file[i] = ("%s/000%d-t.adr"):format(dir, i)
		vim.fn.writefile({ "# " .. i, "", "- Status: Proposed", "- Date: 2026-01-01", "", "body" }, file[i])
	end
	vim.fn.system({ "git", "-C", dir, "add", "." })
	said = {}
	vim.cmd.edit(file[1])
	local offered
	vim.ui.select = function(items, _, cb)
		offered = items
		cb(during(file) ~= "cancel" and file[2] or nil)
	end
	if want.before then want.before(file) end
	adr.set_status("Superseded")
	local function has(i, text)
		return vim.fn.filereadable(file[i]) == 1 and #vim.tbl_filter(function(l) return l == text end, vim.fn.readfile(file[i])) == 1
	end
	local forward = has(1, "- Status: Superseded by [0002](0002-t.adr)")
	local back = has(2, "- Supersedes: [0001](0001-t.adr)")
	assert(forward == want.linked and back == (want.back or want.linked),
		("adr %s: forward=%s back=%s (%s)"):format(name, forward, back, table.concat(said, "; ")))
	assert(vim.fn.filereadable(file[2]) == 0 or has(2, "- Status: Proposed"), "adr " .. name .. ": replacement's status changed")
	assert(vim.tbl_contains(said, "status: Superseded") == want.linked, "adr " .. name .. ": wrong message: " .. table.concat(said, "; "))
	for i = 1, 3 do
		local b = vim.fn.bufnr(file[i])
		if b ~= -1 and vim.api.nvim_buf_is_loaded(b) and not vim.bo[b].modified and vim.fn.filereadable(file[i]) == 1 then
			assert(vim.deep_equal(vim.api.nvim_buf_get_lines(b, 0, -1, false), vim.fn.readfile(file[i])), "adr " .. name .. ": buffer and file differ")
		end
	end
	if want.check then want.check(file, offered) end
	for i = 1, 3 do
		vim.uv.fs_chmod(file[i], 420)
		pcall(vim.cmd, "silent! bwipeout! " .. file[i])
	end
end
local function lines_have(buf, text) return vim.tbl_contains(vim.api.nvim_buf_get_lines(vim.fn.bufnr(buf), 0, -1, false), text) end
local function nothing() end
local function after_first_write(f, fn)
	vim.api.nvim_create_autocmd("BufWritePost", { pattern = f[2], once = true, callback = function()
		vim.uv.fs_chmod(f[1], 292)
		fn()
	end })
end

local ok, err = pcall(function()
	case("saved", nothing, {
		linked = true,
		before = function() vim.api.nvim_buf_set_mark(0, "a", 6, 0, {}) end,
		check = function(f) assert(vim.api.nvim_buf_get_mark(vim.fn.bufnr(f[1]), "a")[1] == 6, "adr: mark lost") end,
	})
	case("cancel", function() return "cancel" end, { linked = false })
	case("vanished", function(f) os.remove(f[2]) end, { linked = false })
	case("deleted", nothing, {
		linked = false,
		before = function(f) os.remove(f[2]) end,
		check = function(f, offered) assert(not vim.tbl_contains(offered, f[2]), "adr: deleted file offered") end,
	})
	case("unsaved", nothing, {
		linked = false,
		before = function(f)
			local b = vim.fn.bufadd(f[2])
			vim.fn.bufload(b)
			vim.api.nvim_buf_set_lines(b, -1, -1, false, { "UNSAVED" })
		end,
		check = function(f) assert(lines_have(f[2], "UNSAVED"), "adr: unsaved edit lost") end,
	})
	case("first-write-fails", nothing, { linked = false, before = function(f) vim.uv.fs_chmod(f[2], 292) end })
	-- between the two writes the first ADR turns read-only
	case("second-write-fails", function(f)
		after_first_write(f, function() end)
	end, {
		linked = false,
		check = function(f)
			assert(said[#said]:find("nothing changed", 1, true) and said[#said]:find(f[1], 1, true), "adr: rollback not reported")
		end,
	})
	case("no-rollback", function(f)
		after_first_write(f, function() vim.fn.writefile({ "THEIRS" }, f[2], "a") end)
	end, {
		linked = false,
		back = true,
		check = function(f)
			assert(vim.tbl_contains(vim.fn.readfile(f[2]), "THEIRS"), "adr: someone else's edit lost")
			assert(said[#said]:find(f[1], 1, true) and said[#said]:find(f[2], 1, true), "adr: both paths belong in the message")
		end,
	})
	-- autocmds that fail after a write, or edit the first ADR during the second one's
	for i = 1, 2 do
		case("post-write-error-" .. i, function(f)
			vim.api.nvim_create_autocmd("BufWritePost", { pattern = f[i], once = true, callback = function() error("post") end })
		end, { linked = true })
	end
	for _, event in ipairs({ "BufReadPost", "BufWritePost" }) do
		case("edited-on-" .. event, function(f)
			vim.api.nvim_create_autocmd(event, { pattern = f[2], once = true, callback = function()
				vim.api.nvim_buf_set_lines(vim.fn.bufnr(f[1]), -1, -1, false, { "MORE" })
			end })
		end, { linked = false, check = function(f) assert(lines_have(f[1], "MORE"), "adr: edit lost") end })
	end
	case("pre-write-error", function(f)
		vim.api.nvim_create_autocmd("BufWritePre", { pattern = f[2], once = true, callback = function()
			vim.fn.writefile({ "THEIRS" }, f[2], "a")
			error("pre")
		end })
	end, { linked = false, check = function(f) assert(vim.bo[vim.fn.bufnr(f[2])].modified, "adr: buffer claims to match the file") end })
	case("edited-meanwhile", function(f) vim.api.nvim_buf_set_lines(vim.fn.bufnr(f[1]), -1, -1, false, { "MORE" }) end, { linked = false })
	case("other-buffer", function(f) vim.cmd.edit(f[3]) end, { linked = true })
end)
vim.ui.select, vim.notify = select, notify
if not ok then error(err, 0) end
