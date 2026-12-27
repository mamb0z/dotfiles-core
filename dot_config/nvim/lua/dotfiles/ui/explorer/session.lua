-- Persist only per-tab Explorer visibility; restored buffers determine roots and revealed files.
local M = {}

function M.capture()
	local tabs = vim.api.nvim_list_tabpages()
	local tab_states = require("dotfiles.ui.explorer").session_state(tabs)
	-- Snacks keeps tree details at runtime; the session records visibility only.
	return { tabs = tab_states }
end

function M.restore(saved, on_restored)
	-- The next session owner waits for this callback, but callers may leave it out.
	on_restored = on_restored or function() end
	if type(saved.tabs) ~= "table" then return on_restored() end
	local states = saved.tabs

	local original_tab = vim.api.nvim_get_current_tabpage()
	local original_win = vim.api.nvim_get_current_win()
	local tabs = vim.api.nvim_list_tabpages()

	local function finish()
		-- Opening sidebars across tabs must not change where the restored session leaves the user.
		if vim.api.nvim_tabpage_is_valid(original_tab) then vim.api.nvim_set_current_tabpage(original_tab) end
		if vim.api.nvim_win_is_valid(original_win) then vim.api.nvim_set_current_win(original_win) end
		on_restored()
	end

	local function restore_tab(index)
		if index > #states then return finish() end

		local state = states[index]
		local tabpage = tabs[index]
		if not tabpage or not vim.api.nvim_tabpage_is_valid(tabpage) or not state.open then
			return restore_tab(index + 1)
		end

		-- Snacks opens asynchronously, so wait before selecting the next saved tab.
		vim.api.nvim_set_current_tabpage(tabpage)
		require("dotfiles.ui.explorer").show(function() restore_tab(index + 1) end)
	end

	-- Session files recreate tabs in order; handles themselves intentionally do not survive restarts.
	restore_tab(1)
end

return M
