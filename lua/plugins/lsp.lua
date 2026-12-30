-- Language servers (installed by mason), keymaps, formatting.
local servers = { "pyright", "ts_ls", "lua_ls", "bashls", "gopls", "yamlls", "ruff" }

-- Does this pyproject.toml have a [tool.<name>] or [tool.<name>.*] table?
local function has_tool(pyproject, name)
	local ok, lines = pcall(vim.fn.readfile, pyproject)
	return ok and vim.iter(lines):any(function(line) return line:find("^%s*%[+%s*tool%." .. name .. "%s*[%.%]]") ~= nil end)
end

-- The nearest folder that configures Ruff, for the server and for \cf; nil when the project doesn't use it (ADR 0022).
local function ruff_root(buf)
	return vim.fs.root(buf, function(name, path)
		return name == "ruff.toml" or name == ".ruff.toml" or (name == "pyproject.toml" and has_tool(path .. "/" .. name, "ruff"))
	end)
end

local function python_formatter(buf)
	local project = vim.fs.root(buf, "pyproject.toml")
	if not ruff_root(buf) or (project and has_tool(project .. "/pyproject.toml", "black")) then return { "black" } end
	if vim.fn.executable("ruff") == 0 then vim.notify("Ruff isn't installed: run `make lsp` in the nvim repo", vim.log.levels.WARN) end
	return { "ruff_format" }
end

return {
	{
		"mason-org/mason.nvim",
		cmd = { "Mason", "MasonInstall", "MasonUpdate" },
		build = ":MasonUpdate",
		opts = { install_root_dir = require("config.plugin_dir") .. "/mason", ui = { border = "rounded", icons = { package_installed = "●", package_pending = "◐", package_uninstalled = "○" } } },
	},

	{
		"mason-org/mason-lspconfig.nvim",
		event = { "BufReadPre", "BufNewFile" },
		ft = "python", -- a notebook opened first fires neither: jupytext reads it (BufReadCmd)
		dependencies = { "mason-org/mason.nvim", "neovim/nvim-lspconfig", "saghen/blink.cmp" },
		config = function()
			-- defaults for every server: tell them what the completion menu supports
			vim.lsp.config("*", { capabilities = require("blink.cmp").get_lsp_capabilities() })
			vim.lsp.config("lua_ls", {
				settings = { Lua = { workspace = { checkThirdParty = false } } }, -- `vim` itself comes from lazydev
			})

			vim.lsp.config("ruff", {
				root_dir = function(buf, on_dir)
					local root = ruff_root(buf)
					if root then on_dir(root) end -- otherwise it would check every git repo with its default rules
				end,
				-- or it registers formatting after on_attach turned it off
				capabilities = { textDocument = { formatting = { dynamicRegistration = false }, rangeFormatting = { dynamicRegistration = false } } },
				on_attach = function(client)
					client.server_capabilities.hoverProvider = false -- K is Pyright's
					-- \cf picks the formatter; conform would fall back to this one when black is missing
					client.server_capabilities.documentFormattingProvider = false
					client.server_capabilities.documentRangeFormattingProvider = false
				end,
			})

			-- installs missing servers and enables every installed one
			-- (mason itself is set up once, by its own spec above)
			require("mason-lspconfig").setup({ ensure_installed = servers, automatic_enable = true })
			-- Rust: rustup's rust-analyzer, not mason's, so it follows each project's pinned toolchain
			if vim.fn.executable("rust-analyzer") == 1 then
				vim.lsp.config("rust_analyzer", {
					-- started from the project root, so rustup reads that project's rust-toolchain.toml
					cmd = function(dispatchers, config)
						return vim.lsp.rpc.start({ "rust-analyzer" }, dispatchers, { cwd = config.root_dir })
					end,
				})
				vim.lsp.enable("rust_analyzer")
			end
		end,
	},

	-- Keymaps for ANY attached server (before: only 4 named servers got them, gopls didn't).
	{
		"neovim/nvim-lspconfig",
		lazy = true,
		init = function()
			vim.api.nvim_create_autocmd("LspAttach", {
				group = vim.api.nvim_create_augroup("archminimal-lsp", { clear = true }),
				callback = function(ev)
					local function map(l, r, desc) vim.keymap.set("n", l, r, { buffer = ev.buf, desc = desc }) end
					-- in an ADR gd follows the link under the cursor (config/adr.lua)
					if not vim.api.nvim_buf_get_name(ev.buf):match("%.adr$") then map("gd", vim.lsp.buf.definition, "Go to definition") end
					map("gD", vim.lsp.buf.declaration, "Go to declaration")
					map("K", vim.lsp.buf.hover, "Hover")
					map("<leader>rn", vim.lsp.buf.rename, "Rename")
					map("<leader>ca", vim.lsp.buf.code_action, "Code action")
					map("<leader>ch", function()
						vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled({ bufnr = ev.buf }), { bufnr = ev.buf })
					end, "Toggle inlay hints")
				end,
			})
		end,
	},

	{
		"rmagatti/goto-preview",
		event = "LspAttach",
		opts = { width = 120, height = 25, default_mappings = true, border = "rounded" }, -- gpd gpi gpr gP
	},

	-- Formatting: conform.nvim replaces formatter.nvim (same tools, faster, async).
	-- <leader>cf formats; :Format still works. Moved off <leader>f, which collided
	-- with <leader>fb/fh/fg and made every <leader>f wait a full timeout.
	{
		"stevearc/conform.nvim",
		cmd = { "ConformInfo", "Format" },
		keys = {
			{ "<leader>cf", function() require("conform").format({ async = true, lsp_format = "fallback" }) end, mode = { "n", "v" }, desc = "Format" },
		},
		opts = {
			formatters_by_ft = {
				sql = { "pg_format" },
				python = python_formatter,
				lua = { "stylua" },
				json = { "jq" },
				go = { "goimports", "gofmt" },
			},
			formatters = {
				ruff_format = { append_args = { "--extension", "ipynb:python" } }, -- a notebook's buffer is Python, not JSON
			},
		},
		config = function(_, opts)
			require("conform").setup(opts)
			vim.api.nvim_create_user_command("Format", function(args)
				-- up to the end of the last line: column 0 would leave that line out
				local last = #vim.fn.getline(args.line2)
				local range = args.count ~= -1 and { start = { args.line1, 0 }, ["end"] = { args.line2, last } } or nil
				require("conform").format({ async = true, lsp_format = "fallback", range = range })
			end, { range = true, desc = "Format buffer or range" })
		end,
	},
}
