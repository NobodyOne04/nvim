-- F5 in a Python file debugs with that project's .venv, not with $VIRTUAL_ENV (where nvim was started)
local dir = vim.fn.resolve(vim.fn.tempname())
local python = dir .. "/.venv/bin/python"
vim.fn.mkdir(dir .. "/.venv/bin", "p")
vim.fn.writefile({ "" }, python)
vim.uv.fs_chmod(python, 493) -- 0755
vim.fn.writefile({ "x = 1" }, dir .. "/a.py")
local venv = vim.env.VIRTUAL_ENV
vim.env.VIRTUAL_ENV = "/elsewhere"
vim.cmd.edit(dir .. "/a.py")

local dap, executable = require("dap"), vim.fn.executable
local adapter, got, kept
vim.fn.executable = function() return 1 end -- CI has no debugpy
dap.adapters.debugpy(function(a) adapter = a end)
vim.fn.executable = executable
local from_other
adapter.enrich_config({ request = "launch", program = dir .. "/a.py" }, function(config) got = config.python end)
vim.cmd.enew()
adapter.enrich_config({ request = "launch", cwd = dir, program = "a.py" }, function(config) from_other = config.python end)
adapter.enrich_config({ request = "launch", pythonPath = "/mine" }, function(config) kept = config end)
vim.wait(2000, function() return got and from_other end)
vim.cmd.buffer(dir .. "/a.py")
local cwd = dap.configurations.python[1].cwd()

vim.env.VIRTUAL_ENV = venv
vim.cmd("bwipeout!")
vim.fn.delete(dir, "rf")
assert(vim.deep_equal(got, { python }), "python-debug: got " .. vim.inspect(got))
assert(vim.deep_equal(from_other, { python }), "python-debug: other project got " .. vim.inspect(from_other))
assert(kept.pythonPath == "/mine" and not kept.python, "python-debug: replaced the Python launch.json names")
assert(cwd == dir, "python-debug: runs in " .. tostring(cwd))
