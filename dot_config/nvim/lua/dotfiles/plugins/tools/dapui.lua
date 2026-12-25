-- keep debugger controls and panels synchronized with DAP session state.
return {
	{
		"mfussenegger/nvim-dap",
		-- A function, so importing this spec never loads the key data.
		keys = function()
			return require("dotfiles.keymaps.specs").dap
		end,
		-- Inline variable values follow DAP itself, whichever path loads it
		-- (keys, dap-ui, or a neotest debug run), instead of loading at startup.
		config = function()
			-- The Go and Python adapters register here too, so <leader>dc offers their
			-- launch configurations without a test run having loaded them first.
			require("lazy").load({ plugins = { "nvim-dap-virtual-text", "nvim-dap-go", "nvim-dap-python" } })
		end,
	},
	{
		"leoluz/nvim-dap-go",
		lazy = true,
		opts = {},
	},
	{
		"mfussenegger/nvim-dap-python",
		lazy = true,
		config = function()
			local dap_python = require("dap-python")
			-- The standalone adapter leaves the project alone; the plugin's "uv" mode runs
			-- `uv run`, which would sync the project's environment just to start debugging.
			dap_python.setup("debugpy-adapter")
			-- An activated or VenvSelect-ed environment still wins over this. Searching up
			-- from the file finds a monorepo package's .venv, and falling back to python3
			-- keeps scripts off the adapter's own isolated interpreter.
			dap_python.resolve_python = function()
				local venv = vim.fs.find({ ".venv", "venv" }, {
					path = vim.fs.dirname(vim.api.nvim_buf_get_name(0)),
					upward = true,
					type = "directory",
				})[1]
				local python = venv and venv .. "/bin/python"
				return python and vim.fn.executable(python) == 1 and python or vim.fn.exepath("python3")
			end
		end,
	},
	{
		"rcarriga/nvim-dap-ui",
		dependencies = { "mfussenegger/nvim-dap", "nvim-neotest/nvim-nio" },
		keys = function()
			return require("dotfiles.keymaps.specs").dapui
		end,
		config = function()
			local dapui = require("dapui")
			dapui.setup({
				layouts = {
					{
						elements = {
							{ id = "scopes", size = 0.4 },
							{ id = "breakpoints", size = 0.2 },
							{ id = "stacks", size = 0.2 },
							{ id = "watches", size = 0.2 },
						},
						position = "right",
						size = 60,
					},
					{
						elements = {
							{ id = "repl", size = 0.5 },
							{ id = "console", size = 0.5 },
						},
						position = "bottom",
						size = 12,
					},
				},
			})

			-- Debug-session events share the manual tab lifecycle so every entry path behaves alike.
			local dap = require("dap")
			dap.listeners.after.event_initialized["dapui_config"] = function()
				require("dotfiles.ui.dap").open()
			end
			dap.listeners.before.event_terminated["dapui_config"] = function()
				require("dotfiles.ui.dap").close()
			end
			dap.listeners.before.event_exited["dapui_config"] = function()
				require("dotfiles.ui.dap").close()
			end
		end,
	},
}
