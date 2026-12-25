-- prefer Homebrew/mise binaries while retaining Mason installations as fallbacks.

-- mason-lspconfig only installs language servers, so the Go and Python debuggers
-- and the Go test runner are requested here instead.
local debug_tools = { "delve", "debugpy", "gotestsum" }

return {
	"mason-org/mason.nvim",
	opts = {
		PATH = "append",
	},
	config = function(_, opts)
		require("mason").setup(opts)
		-- Headless runs (dotfiles upgrade) quit before an install could finish, and a
		-- preview window never debugs anything.
		if #vim.api.nvim_list_uis() == 0 or vim.g.nvim_preview then
			return
		end
		local registry = require("mason-registry")
		local missing = vim.tbl_filter(function(name)
			return not registry.is_installed(name)
		end, debug_tools)
		-- Skip the registry refresh, which can hit the network, once everything is present.
		if #missing == 0 then
			return
		end
		registry.refresh(vim.schedule_wrap(function()
			for _, name in ipairs(missing) do
				local ok, package = pcall(registry.get_package, name)
				if ok and not package:is_installed() and not package:is_installing() then
					package:install()
				end
			end
		end))
	end,
}
