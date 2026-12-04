-- tmux integration: Alt-h/j/k/l moves between nvim splits and tmux panes as if
-- they were one thing; Alt-Shift-h/j/k/l resizes. The tmux side is in the tmux
-- repo (conf/keys.conf): it sends the key to nvim when @pane-is-vim is set,
-- which this plugin does. Ctrl-h/l stay your side-scroll keys.
-- Outside tmux the same keys just move between and resize nvim splits.
-- They work from terminal mode too, so the Claude split (and any terminal) isn't a dead end.
local function ss(fn, key)
	return function()
		-- In a floating terminal (LazyGit) moving would leave the float on screen over the window
		-- that gets the keys: there the key goes to the terminal's program instead.
		if vim.fn.mode() == "t" and vim.api.nvim_win_get_config(0).relative ~= "" then
			return vim.api.nvim_feedkeys(vim.keycode(key), "in", false) -- "i": ahead of keys typed after it
		end
		require("smart-splits")[fn]()
	end
end

return {
	{
		"mrjones2014/smart-splits.nvim",
		lazy = false, -- must start with nvim so tmux knows this pane is nvim
		opts = {
			move = { at_edge = "stop" }, -- same as tmux: no wrapping to the other side
			resize = { amount = 3 },
		},
		keys = {
			{ "<A-h>", ss("move_cursor_left", "<A-h>"), mode = { "n", "t" }, desc = "Split / tmux pane left" },
			{ "<A-j>", ss("move_cursor_down", "<A-j>"), mode = { "n", "t" }, desc = "Split / tmux pane down" },
			{ "<A-k>", ss("move_cursor_up", "<A-k>"), mode = { "n", "t" }, desc = "Split / tmux pane up" },
			{ "<A-l>", ss("move_cursor_right", "<A-l>"), mode = { "n", "t" }, desc = "Split / tmux pane right" },
			{ "<A-H>", ss("resize_left", "<A-H>"), mode = { "n", "t" }, desc = "Resize split left" },
			{ "<A-J>", ss("resize_down", "<A-J>"), mode = { "n", "t" }, desc = "Resize split down" },
			{ "<A-K>", ss("resize_up", "<A-K>"), mode = { "n", "t" }, desc = "Resize split up" },
			{ "<A-L>", ss("resize_right", "<A-L>"), mode = { "n", "t" }, desc = "Resize split right" },
		},
	},
}
