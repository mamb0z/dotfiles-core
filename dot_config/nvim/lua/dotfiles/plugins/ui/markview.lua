return {
	"OXY2DEV/markview.nvim",
	dependencies = {
		"nvim-treesitter/nvim-treesitter",
		"nvim-tree/nvim-web-devicons",
	},
	ft = { "markdown" },
	config = function(_, opts)
		require("markview").setup(opts)
		-- Markview skips redraws between preview modes, so refresh even before the cursor moves.
		vim.api.nvim_create_autocmd("ModeChanged", {
			pattern = { "*:[iR]", "[iR]:*" },
			callback = function(event)
				if require("markview.state").buf_attached(event.buf) then
					require("markview.actions").render(event.buf)
				end
			end,
		})
	end,
	opts = {
		preview = {
			-- Attach to Markdown even when fancy comment rendering is disabled.
			condition = function(buf)
				return vim.bo[buf].filetype == "markdown" and vim.bo[buf].buftype ~= "nofile"
			end,
			-- Keep the cursor line rendered until you start inserting or replacing text.
			modes = { "n", "no", "c", "v", "V", "\22", "i", "R" },
			hybrid_modes = { "i", "R" },
			linewise_hybrid_mode = true,
		},
	},
}
