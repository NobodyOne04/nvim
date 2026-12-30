-- \cV: the right delimiter also in a large file, the text untouched, our keys still ours.
local dir = vim.fn.resolve(vim.fn.tempname())
vim.fn.mkdir(dir, "p")
local csvview = require("csvview")

local function check(name, lines, filetype, delimiter)
	vim.fn.writefile(lines, dir .. "/" .. name)
	vim.cmd.edit(vim.fn.fnameescape(dir .. "/" .. name))
	assert(vim.bo.filetype == filetype, name .. " has filetype " .. vim.bo.filetype)
	local tab = vim.fn.maparg("<Tab>", "n")
	local attached
	vim.api.nvim_create_autocmd("User", { pattern = "CsvViewAttach", once = true, callback = function() attached = true end })
	vim.api.nvim_feedkeys(vim.keycode("<leader>cV"), "mx", false)
	assert(vim.wait(20000, function() return attached end), name .. ": no table")
	assert(vim.b.csvview_info.delimiter.text == delimiter, name .. ": delimiter " .. vim.inspect(vim.b.csvview_info.delimiter.text))
	assert(vim.fn.maparg("<Tab>", "n") == tab and tab ~= "", name .. ": <Tab> changed")
	vim.api.nvim_feedkeys(vim.keycode("<leader>cV"), "mx", false)
	assert(not csvview.is_enabled(0), name .. ": still a table after the second \\cV")
	assert(not vim.bo.modified and vim.deep_equal(vim.api.nvim_buf_get_lines(0, 0, -1, false), lines), name .. ": text changed")
	vim.cmd("bwipeout!")
end

local ok, err = pcall(function()
	check("a.csv", { "id,name", '1,"x, y"' }, "csv", ",")
	check("a.tsv", { "id\tname", "1\ta, b, c" }, "tsv", "\t")
	check("a.txt", { "id;name", "1;x", "2;y" }, "text", ";")
	local large = {} -- guessing takes the commas here
	for i = 1, 90000 do large[i] = ("%d\ta, b: c\tx,y,z %d"):format(i, i) end
	check("large.tsv", large, "bigfile", "\t")
end)
vim.fn.delete(dir, "rf")
if not ok then error("csv-table: " .. err, 0) end
