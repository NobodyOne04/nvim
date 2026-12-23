local privacy = require("config.privacy")
local sent = 0
local selection = { filePath = "/project/.env.local", text = "fixture" }
local function read() return selection end
local sel = {
	get_visual_selection = read, get_visual_selection_from_marks = read, get_latest_selection = read,
	send_selection_update = function() sent = sent + 1 end,
}
privacy.guard_selection(sel)
assert(not sel.get_visual_selection() and not sel.get_visual_selection_from_marks() and not sel.get_latest_selection())
sel.send_selection_update(selection)
assert(sent == 0)
selection.filePath = "/project/main.py"
assert(sel.get_visual_selection() == selection)
sel.send_selection_update(selection)
assert(sent == 1)
for _, name in ipairs({ ".env", ".env.dev", ".envrc", ".env-local", ".env_prod", "test.KEY", ".ssh/config", "id_ed25519", "cert.pem" }) do
	assert(privacy.sensitive("/project/" .. name), name)
end
local buf = vim.api.nvim_create_buf(false, true)
vim.api.nvim_buf_set_name(buf, vim.fn.tempname() .. ".key")
assert(vim.b[buf].copilot_disabled)
vim.api.nvim_buf_delete(buf, { force = true })
assert(#vim.api.nvim_get_autocmds({ group = "archminimal-notebook", event = "FileType" }) == 0)
