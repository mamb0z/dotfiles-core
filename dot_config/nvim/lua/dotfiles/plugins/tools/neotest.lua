-- expose one test workflow across languages and integrate Java debug runs.
return {
	{
		"nvim-neotest/neotest",
		dependencies = {
			"nvim-neotest/nvim-nio",
			"nvim-lua/plenary.nvim",
			"antoinemadec/FixCursorHold.nvim",
			"nvim-treesitter/nvim-treesitter",
			"rcasia/neotest-java",
			-- Follow releases: main can require a newer Go parser than the installed one.
			{ "fredrikaverpil/neotest-golang", version = "*" },
			"nvim-neotest/neotest-python",
		},
		-- A function, so importing this spec never loads the key data.
		keys = function()
			return require("dotfiles.keymaps.specs").neotest
		end,
		config = function()
			-- setup() merges over its defaults, so a partial table is the
			-- documented call shape even though the parameter type is complete.
			---@diagnostic disable-next-line: missing-fields
			require("neotest").setup({
				adapters = {
					require("neotest-java")({}),
					-- gotestsum writes results to a file; plain `go test` JSON on stdout can
					-- arrive corrupted and lose results.
					require("neotest-golang")({ runner = "gotestsum" }),
					require("neotest-python")({
						-- Step into library code too, matching what Go and Java debugging allow.
						dap = { justMyCode = false },
					}),
				},
				icons = {
					passed = "✓",
					running = "●",
					failed = "✗",
					skipped = "↓",
					unknown = "?",
				},
				---@diagnostic disable-next-line: missing-fields
				floating = {
					border = "rounded",
					max_height = 0.8,
					max_width = 0.8,
				},
			})

			-- Patch nvim-java's enrich_config to handle attach requests (used by neotest-java)
			-- Without this, debugging tests fails because attach requests don't have mainClass
			local ok, DapSetup = pcall(require, "java-dap.setup")
			if ok then
				local orig_enrich = DapSetup.enrich_config
				function DapSetup:enrich_config(config)
					if config.request == "attach" then
						return vim.deepcopy(config)
					end
					return orig_enrich(self, config)
				end
			end
		end,
	},
	{
		"theHamsta/nvim-dap-virtual-text",
		dependencies = { "mfussenegger/nvim-dap", "nvim-treesitter/nvim-treesitter" },
		-- With no trigger this loaded nvim-dap at every startup; nvim-dap's own
		-- config (tools/dapui.lua) now pulls it in the first time DAP loads.
		lazy = true,
		opts = {},
	},
}
