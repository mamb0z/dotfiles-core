-- feed Copilot through the completion menu instead of competing ghost-text
-- and panel UIs. The blink-copilot provider is declared in plugins/lsp/blink.lua.
return {
	{
		"zbirenbaum/copilot.lua",
		cmd = "Copilot",
		event = "InsertEnter",
		-- Startup enables at most one provider, and Blink owns its suggestion UI.
		enabled = vim.g.ai_completion == "copilot",
		main = "copilot",
		opts = function()
			return {
				-- Both off again: blink-copilot already shows Copilot in the menu,
				-- so ghost text and the panel would duplicate every suggestion.
				suggestion = { enabled = false }, -- ghost text competes with the menu
				panel = { enabled = false }, -- the menu is the only surface
				-- Pin the interpreter instead of taking `node` off PATH. Neovide
				-- spawns nvim through `zsh -c`, which does not source .zshrc and so
				-- never activates mise, leaving Homebrew's node -- ad-hoc signed,
				-- with a build hash for an identifier -- to ask the keychain for the
				-- Copilot token. macOS cannot pin a durable ACL entry to that, so
				-- the prompt returns on every launch. The mise shim resolves without
				-- activation and lands on a Developer ID binary, whose grant sticks.
				copilot_node_command = vim.fn.expand("~/.local/share/mise/shims/node"),
				filetypes = {
					java = false,
				},
			}
		end,
	},
}
