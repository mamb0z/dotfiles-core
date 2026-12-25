-- label relative lines with left-hand digits only (1..5, 11..55, ...) so a
-- vertical jump keeps the counting hand on the left and j/k on the right.
-- The labels are remapped back to real counts, so 11j still moves 6 lines.
return {
	"mluders/comfy-line-numbers.nvim",

	-- Rendering happens through 'statuscolumn' and the autocmds setup()
	-- installs, so it only has to be loaded once the UI exists.
	event = "VeryLazy",

	init = function()
		-- Sessions save 'statuscolumn' via localoptions, so a restore that runs
		-- before VeryLazy redraws `v:lua.get_label` while it is still undefined.
		-- Plain numbers fill in until the plugin replaces this global on load.
		_G.get_label = _G.get_label
			or function(absnum)
				return string.format("%" .. vim.wo.numberwidth .. "d", absnum)
			end
	end,

	-- Defaults already blank the column for terminal and nofile buffers, which
	-- covers terminal buffers, the Snacks explorer tree, dashboard and Aerial here.
	opts = {},

	config = function(_, opts)
		local comfy = require("comfy-line-numbers")
		-- The plugin repaints every window's number column whenever any window
		-- opens, and can only blank a window, not skip it. Prompt windows keep
		-- their own column, so the explorer's search box shows its icon and never
		-- flashes a line number "1". setup() registers this global, so wrap it first.
		local update = _G.update_status_column
		_G.update_status_column = function()
			local prompts = {}
			for _, win in ipairs(vim.api.nvim_list_wins()) do
				if vim.bo[vim.api.nvim_win_get_buf(win)].buftype == "prompt" then
					prompts[win] = vim.wo[win].statuscolumn
				end
			end
			update()
			for win, column in pairs(prompts) do
				vim.api.nvim_set_option_value("statuscolumn", column, { win = win, scope = "local" })
			end
		end
		comfy.setup(opts)
		-- setup() runs `vim.opt.relativenumber = true`, which also lands on the
		-- window already on screen. On the startup dashboard (nonumber) that
		-- shows a bare relative column until some enter event clears it.
		for _, win in ipairs(vim.api.nvim_list_wins()) do
			if not vim.wo[win].number then
				vim.wo[win].relativenumber = false
			end
		end
	end,
}
