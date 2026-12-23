local root = vim.fn.tempname()
vim.fn.mkdir(root, "p")
local ok, err = pcall(function()
	assert(vim.uv.fs_symlink(root, root .. "/alias"))
	for _, case in ipairs({
		{ "tiny.json", { "[]" }, "json" },
		{ "min.json", { string.rep(" ", 1200) .. "[]" }, "bigfile" },
		{ "large.json", vim.fn["repeat"]({ string.rep(" ", 900) }, 1800), "bigfile" },
	}) do
		assert(vim.fn.writefile(case[2], root .. "/" .. case[1]) == 0)
		assert(vim.uv.fs_symlink(root .. "/" .. case[1], root .. "/link-" .. case[1]))
		vim.cmd.edit(vim.fn.fnameescape(root .. "/alias/link-" .. case[1]))
		assert(vim.bo.filetype == case[3], case[1] .. ": " .. vim.bo.filetype)
		if case[3] == "bigfile" then assert(vim.wo.foldmethod == "manual") end
		vim.cmd.bwipeout()
	end
end)
vim.fn.delete(root .. "/alias")
vim.fn.delete(root, "rf")
assert(ok, err)
