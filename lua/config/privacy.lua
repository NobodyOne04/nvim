local M = {}

local function matches(path)
	local name = vim.fs.basename(path):lower()
	return name:match("^%.env") or name:match("%.env$")
		or name:match("%.pem$") or name:match("%.key$") or name:match("%.p12$") or name:match("%.pfx$")
		or name:match("^id_rsa") or name:match("^id_ed25519") or name:match("^id_ecdsa")
		or name == ".netrc" or name == ".npmrc" or name == "credentials" or name == "credentials.json"
		or path:lower():find("/.ssh/", 1, true) or path:lower():find("/.aws/", 1, true)
end

function M.sensitive(path)
	if not path or path == "" then return false end
	local real = vim.uv.fs_realpath(path)
	return not not (matches(path) or (real and real ~= path and matches(real)))
end

function M.protect(buf)
	if not M.sensitive(vim.api.nvim_buf_get_name(buf)) then return end
	-- Keep the buffer protected after a rename until it is wiped.
	vim.b[buf].copilot_disabled = true
	for _, client in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
		if client.name:lower():find("copilot", 1, true) then vim.lsp.buf_detach_client(buf, client.id) end
	end
end

function M.guard_selection(sel)
	-- Filter both the live and the just-ended visual selection before caching it.
	for _, key in ipairs({ "get_visual_selection", "get_visual_selection_from_marks", "get_latest_selection" }) do
		local original = sel[key]
		sel[key] = function(...)
			local s = original(...)
			if s and M.sensitive(s.filePath) then return nil end
			return s
		end
	end
	local send = sel.send_selection_update
	sel.send_selection_update = function(s)
		if s and not M.sensitive(s.filePath) then return send(s) end
	end
end

return M
