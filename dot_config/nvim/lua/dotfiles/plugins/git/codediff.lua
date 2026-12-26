-- CodeDiff supplies repository review, file diffs, and line history through one lazy command.
local function preferred_layout()
	-- Leave enough room for two readable code panes and the file explorer.
	return vim.o.columns < 180 and "inline" or "side-by-side"
end

local function adjust_layout()
	if not package.loaded.codediff then
		return
	end
	local tab = vim.api.nvim_get_current_tabpage()
	-- A manual toggle belongs to its review tab; otherwise resizing would
	-- immediately replace the user's choice with the width-based default.
	local layout = vim.t[tab].codediff_layout or preferred_layout()
	require("codediff").setup({ diff = { layout = layout } })
	-- CodeDiff's own toggle preserves the session; merge views cannot use inline mode.
	local lifecycle = require("codediff.ui.lifecycle")
	local session = lifecycle.get_session(tab)
	if session and not session.result_win and session.layout ~= layout then
		require("codediff.ui.view").toggle_layout(tab)
	end
end

return {
	"esmuellert/codediff.nvim",
	cmd = "CodeDiff",
	-- Updates can require a new native diff library, which :CodeDiff otherwise
	-- downloads synchronously on first use and freezes the editor until curl ends.
	build = ":CodeDiff install",
	opts = function()
		return {
			diff = { layout = preferred_layout() },
			-- Start reviewing the modified code immediately instead of focusing the navigation panel.
			explorer = { initial_focus = "modified" },
			history = { initial_focus = "modified" },
			-- The <leader>h mode (ui/codediff) invokes these callbacks, so no longer
			-- leader-h mappings delay its entry.
			keymaps = {
				view = {
					-- q leaves the <leader>h mode; an extra press must not also close
					-- the diff, which stays on leader-gc.
					quit = false,
					stage_hunk = "<Plug>(CodeDiff-stage)",
					unstage_hunk = "<Plug>(CodeDiff-unstage)",
					discard_hunk = "<Plug>(CodeDiff-discard)",
				},
			},
		}
	end,
	init = function()
		-- Match the Git-hunk prefix in read-only revision buffers and explorer panes too.
		vim.keymap.set("n", "<leader>h", function()
			require("dotfiles.ui.codediff").activate()
		end, {
			desc = "CodeDiff navigation",
			nowait = true,
		})
		local group = vim.api.nvim_create_augroup("ProjectCodeDiffTabs", { clear = true })
		-- Recheck hidden diff tabs when revisited, as well as the visible tab after resizing.
		vim.api.nvim_create_autocmd({ "VimResized", "TabEnter" }, {
			group = group,
			callback = function()
				vim.schedule(adjust_layout)
			end,
		})
		-- Lifecycle events make the close shortcut safe in ordinary tabs.
		vim.api.nvim_create_autocmd("User", {
			group = group,
			pattern = "CodeDiffOpen",
			callback = function(event)
				vim.api.nvim_tabpage_set_var(event.data.tabpage, "codediff_view", true)
				-- Whole-repository reviews share one tab; file views identify the code being compared.
				local tab = event.data.tabpage
				local mode = event.data.mode
				vim.api.nvim_tabpage_set_var(tab, "codediff_mode", mode)
				local filename = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(0), ":t")
				vim.api.nvim_tabpage_set_var(
					tab,
					"tabname",
					mode == "explorer" and "DiffWhole" or mode == "history" and "File History" or "d " .. filename
				)
				if mode == "explorer" then
					local other = require("dotfiles.ui.codediff").find_review(tab)
					if other then
						-- Let CodeDiff register the new session before closing its duplicate.
						vim.schedule(function()
							if vim.api.nvim_tabpage_is_valid(other) and vim.api.nvim_tabpage_is_valid(tab) then
								require("codediff.ui.lifecycle").close(tab)
								vim.api.nvim_set_current_tabpage(other)
							end
						end)
					end
				end
			end,
		})
		vim.api.nvim_create_autocmd("User", {
			group = group,
			pattern = "CodeDiffClose",
			callback = function(event)
				if vim.api.nvim_tabpage_is_valid(event.data.tabpage) then
					vim.api.nvim_tabpage_set_var(event.data.tabpage, "codediff_view", false)
					-- Clear ownership and its layout preference together when a view closes.
					pcall(vim.api.nvim_tabpage_del_var, event.data.tabpage, "codediff_mode")
					pcall(vim.api.nvim_tabpage_del_var, event.data.tabpage, "codediff_layout")
					pcall(vim.api.nvim_tabpage_del_var, event.data.tabpage, "tabname")
				end
			end,
		})
	end,
}
