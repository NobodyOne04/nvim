-- Every key this config sets is in the README. Keys a plugin sets by itself (surround, git-conflict, ...) aren't
-- visible here: add those by hand.
local keys = {}
for _, plugin in pairs(require("lazy.core.config").plugins) do
	for _, key in ipairs(require("lazy.core.plugin").values(plugin, "keys", true) or {}) do
		keys[type(key) == "table" and key[1] or key] = plugin.name
	end
end
-- map("n", "lhs", ...), map({ "n", "x" }, "lhs", ...) and the buffer-local map("lhs", fn, "desc")
for _, file in ipairs(vim.fn.glob("lua/**/*.lua", false, true)) do
	local code = table.concat(vim.fn.readfile(file), "\n")
	for _, call in ipairs({ "[%s.]map(%b())", "keymap%.set(%b())" }) do
		for args in code:gmatch(call) do
			local lhs = args:match('^%("%a",%s*"([^"]+)"') or args:match('^%(%b{},%s*"([^"]+)"') or (call:find("^%[") and args:match('^%("([^"]+)",'))
			if lhs then keys[lhs] = file end
		end
	end
end

local documented = {}
for code in table.concat(vim.fn.readfile("README.md"), "\n"):gmatch("`([^`\n]+)`") do documented[code] = true end
local missing = {}
for lhs, from in pairs(keys) do
	-- the README writes \x for <leader>x, <M-x> for <A-x> and F5 for <F5>
	local key = lhs:gsub("<leader>", "\\"):gsub("<A%-", "<M-"):gsub("^<(F%d+)>$", "%1")
	if not documented[key] then missing[#missing + 1] = key .. " (" .. from .. ")" end
end
table.sort(missing)
assert(vim.tbl_count(keys) > 100, "readme-keys: found only " .. vim.tbl_count(keys) .. " keys, the search is broken")
assert(#missing == 0, "keys missing from the README tables: " .. table.concat(missing, ", "))
