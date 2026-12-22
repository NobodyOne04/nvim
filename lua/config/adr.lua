-- Architecture Decision Records: docs/adr/NNNN-title.adr, markdown with a "- Status:" line.
-- Only a Proposed ADR can change status here; decided ones are history and stay as they are.
local M = {}

local ns = vim.api.nvim_create_namespace("adr")
local STATUS_HL = {
	Proposed = "AdrProposed",
	Accepted = "AdrAccepted",
	Rejected = "AdrRejected",
	Deprecated = "AdrDeprecated",
	Superseded = "AdrSuperseded",
}

local function notify(msg, level) vim.notify(msg, level or vim.log.levels.INFO, { title = "ADR" }) end

-- first line matching pattern: row (1-based), text
local function find_line(buf, pattern)
	for i, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, 40, false)) do
		if line:match(pattern) then return i, line end
	end
end

local function title_of(lines)
	for _, l in ipairs(lines) do
		local t = l:match("^#%s+(.+)")
		if t then return t end
	end
	return ""
end

-- every .adr file in the repo, sorted by name (= by number)
-- shortcut: needs git; outside a repo it only sees the current file's folder
function M.list()
	local root = vim.fs.root(0, ".git")
	local files
	if root then
		files = vim.fn.systemlist({ "git", "-C", root, "ls-files", "-co", "--exclude-standard", "--", "*.adr" })
		files = vim.tbl_map(function(f) return root .. "/" .. f end, vim.v.shell_error == 0 and files or {})
	else
		files = vim.fn.glob(vim.fn.expand("%:p:h") .. "/*.adr", false, true)
	end
	-- git still lists a tracked file that was deleted but not committed
	files = vim.tbl_filter(function(f) return vim.fn.filereadable(f) == 1 end, files)
	table.sort(files, function(a, b) return vim.fs.basename(a) < vim.fs.basename(b) end)
	return files
end

function M.pick()
	local items = {}
	for _, file in ipairs(M.list()) do
		local lines = vim.fn.readfile(file, "", 40)
		local status = "?"
		for _, l in ipairs(lines) do
			status = l:match("^%- Status:%s*(%a+)") or status
		end
		items[#items + 1] = { file = file, text = ("%-10s %s"):format(status, title_of(lines)) }
	end
	if #items == 0 then return notify("no .adr files in this repo", vim.log.levels.WARN) end
	Snacks.picker({ title = "ADRs", items = items, format = "text", preview = "file" })
end

-- ]A / [A: next or previous ADR by number
function M.jump(step)
	local files, cur = M.list(), vim.api.nvim_buf_get_name(0)
	for i, f in ipairs(files) do
		if f == cur then
			local target = files[i + step]
			if target then return vim.cmd.edit(vim.fn.fnameescape(target)) end
			return notify(step > 0 and "last ADR" or "first ADR")
		end
	end
end

-- colour the status word
function M.decorate(buf)
	vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
	local row, line = find_line(buf, "^%- Status:")
	if not row then return end
	local s, word = line:match("^%- Status:%s*()(%a+)")
	if STATUS_HL[word] then
		vim.api.nvim_buf_set_extmark(buf, ns, row - 1, s - 1, { end_col = s - 1 + #word, hl_group = STATUS_HL[word] })
	end
end

local function link(from_file, to_file)
	local rel = vim.fs.relpath(vim.fs.dirname(from_file), to_file) or to_file
	return ("[%s](%s)"):format(vim.fs.basename(to_file):match("^%d+") or vim.fs.basename(to_file), rel)
end

-- the replacing ADR with "- Supersedes: …" right after its Date line; its status is untouched
local function with_supersedes(lines, entry)
	lines = vim.list_slice(lines)
	local at = 0
	for i, l in ipairs(lines) do
		if l:match("^%- Supersedes:") then
			if not l:find(entry, 1, true) then lines[i] = l .. ", " .. entry end
			return lines
		end
		if l:match("^%- Date:") or l:match("^%- Status:") then at = i end
	end
	table.insert(lines, at + 1, "- Supersedes: " .. entry)
	return lines
end

local function get(buf) return vim.api.nvim_buf_get_lines(buf, 0, -1, false) end

-- touch only the lines that differ: replacing the rest too would drop the marks on them
local function put(buf, new)
	local old, first, last = get(buf), 1, 0
	while first <= math.min(#old, #new) and old[first] == new[first] do first = first + 1 end
	while last < math.min(#old, #new) - first + 1 and old[#old - last] == new[#new - last] do last = last + 1 end
	vim.api.nvim_buf_set_lines(buf, first - 1, #old - last, false, vim.list_slice(new, first, #new - last))
end

-- replace the text and :write it; if that didn't reach the disk the buffer is put back. Returns ok, error
local function save(buf, lines)
	local before, modified, confirm = get(buf), vim.bo[buf].modified, vim.o.confirm
	local file = vim.api.nvim_buf_get_name(buf)
	local function disk() return select(2, pcall(vim.fn.readfile, file)) end
	local on_disk = disk()
	vim.o.confirm = false -- fail instead of asking, half way through a pair of files
	local ok, err = pcall(function()
		put(buf, lines)
		vim.api.nvim_buf_call(buf, function() vim.cmd("silent write") end)
		assert(not vim.bo[buf].modified, "not written")
	end)
	vim.o.confirm = confirm
	-- an autocmd can fail after the write: then the file has the new text, and that is what counts
	ok = ok or vim.deep_equal(disk(), lines)
	if not ok and vim.api.nvim_buf_is_valid(buf) then
		pcall(put, buf, before)
		vim.bo[buf].modified = modified or not vim.deep_equal(disk(), on_disk)
	end
	return ok, err
end

-- both ADRs or neither: the replacement first, so when it can't be written nothing has changed yet
-- `tick`: the state of the first ADR that `lines` was made from
local function supersede(buf, lines, tick, this, choice)
	local ERROR = vim.log.levels.ERROR
	if vim.fn.filereadable(choice) == 0 then return notify("nothing changed: can't read " .. choice, ERROR) end
	local nbuf = vim.fn.bufadd(choice)
	vim.fn.bufload(nbuf)
	vim.cmd("silent! checktime " .. nbuf)
	if vim.bo[nbuf].modified then return notify("nothing changed: unsaved edits in " .. choice, ERROR) end
	if vim.bo[nbuf].readonly or vim.bo[buf].readonly then
		return notify("nothing changed: read-only: " .. (vim.bo[buf].readonly and this or choice), ERROR)
	end

	local before = get(nbuf)
	local ok, err = save(nbuf, with_supersedes(before, link(choice, this)))
	if not ok then return notify(("nothing changed: can't write %s (%s)"):format(choice, err), ERROR) end
	local written = get(nbuf)
	if vim.api.nvim_buf_is_loaded(buf) and vim.api.nvim_buf_get_name(buf) == this
		and vim.api.nvim_buf_get_changedtick(buf) == tick then
		ok, err = save(buf, lines)
	else
		ok, err = false, "it was edited meanwhile"
	end
	if ok then return true end

	-- undo the first write, unless someone else has changed that file since
	vim.cmd("silent! checktime " .. nbuf)
	local same = not vim.bo[nbuf].modified and vim.deep_equal(get(nbuf), written)
	if same and save(nbuf, before) then return notify(("nothing changed: can't write %s (%s)"):format(this, err), ERROR) end
	notify(("can't write %s (%s)\n%s already says it supersedes it: remove that link, or try again"):format(this, err, choice), ERROR)
end

function M.set_status(status)
	local buf = vim.api.nvim_get_current_buf()
	local row, line = find_line(buf, "^%- Status:")
	if not row then return notify("no '- Status:' line in this file", vim.log.levels.ERROR) end
	local current = line:match("^%- Status:%s*(%a+)")
	if current ~= "Proposed" then
		return notify(("status is %s; only Proposed ADRs can be changed"):format(current or "?"), vim.log.levels.WARN)
	end

	local function decided(text)
		local lines = get(buf)
		lines[row] = "- Status: " .. text
		-- the date records when it was decided
		local drow = find_line(buf, "^%- Date:")
		if drow then lines[drow] = "- Date: " .. os.date("%Y-%m-%d") end
		return lines
	end

	if status ~= "Superseded" then
		local ok, err = save(buf, decided(status))
		if not ok then return notify("not saved: " .. err, vim.log.levels.ERROR) end
		M.decorate(buf)
		return notify("status: " .. status)
	end

	local this, tick = vim.api.nvim_buf_get_name(buf), vim.api.nvim_buf_get_changedtick(buf)
	local others = vim.tbl_filter(function(f) return f ~= this end, M.list())
	vim.ui.select(others, {
		prompt = "Superseded by",
		format_item = function(f) return vim.fs.basename(f) end,
	}, function(choice)
		if not choice then return end
		-- the picker is asynchronous: the file may have been closed, renamed, edited or reloaded meanwhile
		if vim.api.nvim_buf_is_loaded(buf) then vim.cmd("silent! checktime " .. buf) end
		if not vim.api.nvim_buf_is_loaded(buf) or vim.api.nvim_buf_get_name(buf) ~= this
			or vim.api.nvim_buf_get_changedtick(buf) ~= tick then
			return notify("nothing changed: this ADR was edited while you were choosing", vim.log.levels.WARN)
		end
		if supersede(buf, decided("Superseded by " .. link(this, choice)), tick, this, choice) then
			M.decorate(buf)
			notify("status: Superseded")
		end
	end)
end

-- gd: open the target of the [text](path) link under the cursor, path relative to this file
-- gpd: same, in a float sized like goto-preview's (lsp.lua)
function M.follow(float)
	local line, col = vim.api.nvim_get_current_line(), vim.api.nvim_win_get_cursor(0)[2] + 1
	for s, path, e in line:gmatch("()%[[^%]]*%]%(([^)%s#]+)[^)]*%)()") do
		if col >= s and col < e then
			local file = vim.fs.normalize(vim.fs.joinpath(vim.fn.expand("%:p:h"), path))
			if not vim.uv.fs_stat(file) then return notify("no such file: " .. path, vim.log.levels.WARN) end
			if not float then return vim.cmd.edit(vim.fn.fnameescape(file)) end
			local fbuf = vim.fn.bufadd(file)
			vim.fn.bufload(fbuf)
			local w, h = math.min(120, vim.o.columns - 4), math.min(25, vim.o.lines - 4)
			return vim.api.nvim_open_win(fbuf, true, {
				relative = "cursor", row = 1, col = 0, width = w, height = h, border = "rounded", title = " " .. path .. " ",
			})
		end
	end
	notify("no link under the cursor")
end

function M.attach(buf)
	local map = function(lhs, fn, desc) vim.keymap.set("n", lhs, fn, { buffer = buf, desc = desc }) end
	map("gd", function() M.follow() end, "Go to linked ADR")
	map("gpd", function() M.follow(true) end, "Peek linked ADR")
	map("]A", function() M.jump(1) end, "Next ADR")
	map("[A", function() M.jump(-1) end, "Previous ADR")
	map("<leader>Aa", function() M.set_status("Accepted") end, "Accept")
	map("<leader>Ar", function() M.set_status("Rejected") end, "Reject")
	map("<leader>Ad", function() M.set_status("Deprecated") end, "Deprecate")
	map("<leader>As", function() M.set_status("Superseded") end, "Supersede")
	M.decorate(buf)
	vim.api.nvim_create_autocmd({ "TextChanged", "InsertLeave" }, {
		buffer = buf,
		callback = function(ev) M.decorate(ev.buf) end,
	})
end

return M
