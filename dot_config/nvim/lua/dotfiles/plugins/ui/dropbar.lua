-- Let Dropbar handle clicks and keyboard navigation while Aerial keeps the outline.
return {
	"Bekaboo/dropbar.nvim",
	lazy = false,
	keys = {
		{
			"<leader>b",
			function()
				require("dropbar.api").pick()
			end,
			desc = "Pick breadcrumb",
		},
	},
	opts = {
		bar = {
			enable = function(buf, win)
				-- Keep plain files navigable without a parser. Sidebars, floats and
				-- Sidekick terminals need the full height of their own layouts.
				return vim.bo[buf].buftype == ""
					and vim.api.nvim_buf_get_name(buf) ~= ""
					and vim.fn.win_gettype(win) == ""
					and vim.wo[win].winbar == ""
					and vim.bo[buf].filetype ~= "snacks_dashboard"
					and vim.bo[buf].filetype ~= "sidekick_terminal"
			end,
		},
		sources = {
			path = {
				-- Leave space for symbols. The statusline already shows the full path.
				max_depth = 3,
				modified = function(sym)
					-- Keep the filename intact for matching entries in the dropdown.
					sym.icon = "● " .. sym.icon
					return sym
				end,
			},
		},
	},
}
