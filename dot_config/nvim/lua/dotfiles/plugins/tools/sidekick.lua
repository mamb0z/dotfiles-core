-- run the installed Claude and Codex CLIs in their own tabs, using the
-- subscription login each CLI already has instead of an API key.
return {
	{
		"folke/sidekick.nvim",
		-- A preview window is read-only, so there is nothing to ask an agent to edit.
		enabled = not vim.g.nvim_preview,
		cmd = "Sidekick",
		-- A function, so importing this spec never loads the key data.
		keys = function()
			return require("dotfiles.keymaps.specs").sidekick
		end,
		opts = {
			-- Next-edit suggestions need a Copilot subscription; inline suggestions
			-- stay with Minuet and the local AI gateway (tools/minuet.lua).
			nes = { enabled = false },
			cli = {
				win = {
					-- Each agent gets a full tab page; Sidekick itself only offers splits and floats.
					config = function(terminal)
						require("dotfiles.ui.agent_tabs").attach(terminal)
					end,
				},
				-- tmux keeps a conversation running after Neovim closes, so reopening
				-- the same directory picks it up again.
				mux = { enabled = true, backend = "tmux" },
				-- Claude's fullscreen view scrolls its own chat. Without this, Sidekick
				-- catches the wheel first and drops the terminal into normal mode.
				tools = { claude = { native_scroll = true } },
			},
		},
	},
}
