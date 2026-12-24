-- merge LSP and AI candidates into one completion UI with deliberate keys.

-- At most one AI source, chosen by vim.g.ai_completion in init.lua. Preview
-- windows and the "off" backend never load either provider's Blink module.
-- Only known backends contribute a source; "off" must never fall back to Minuet.
local ai_source = not vim.g.nvim_preview
	and (vim.g.ai_completion == "copilot" or vim.g.ai_completion == "minuet")
	and vim.g.ai_completion
local default_sources = { "lsp", "snippets" }
if ai_source then
	table.insert(default_sources, 2, ai_source)
end

return {
	"saghen/blink.cmp",
	-- A tagged release so blink fetches its prebuilt fuzzy-matcher binary
	-- instead of needing a Rust toolchain to build one.
	version = "1.*",
	-- No lazy event: plugins/lsp/masonlsp.lua takes this plugin's LSP capabilities
	-- at startup, before any server is configured, so it is a dependency there
	-- and loads then. Declaring InsertEnter as well would only be misleading.
	dependencies = {
		-- Only fetched when Copilot is the selected backend.
		{ "fang2hou/blink-copilot", version = "1.*", enabled = ai_source == "copilot" },
	},
	opts = {
		-- Snacks picker inputs are prompt buffers, which blink skips by default;
		-- force it there so the picker_kinds source can complete `kind:` filters.
		enabled = function()
			return vim.bo.filetype == "snacks_picker_input" and "force" or true
		end,
		-- Completion-menu keys are internal to blink, not part of the global layer.
		keymap = {
			preset = "enter",
			-- Blink's own fallback defers the picker's <CR>, where leaving insert mode
			-- only takes effect on the next key, so a jump needed Enter twice.
			-- A <Cmd> mapping confirms right away; accepting a `kind:` item still wins.
			["<CR>"] = {
				"accept",
				function()
					if vim.bo.filetype == "snacks_picker_input" then
						return vim.keycode("<Cmd>lua require('dotfiles.ui.picker_kinds').confirm()<CR>")
					end
				end,
				"fallback",
			},
			["<C-k>"] = { "select_prev", "fallback" },
			["<C-j>"] = { "select_next", "fallback" },
			["<C-b>"] = { "scroll_documentation_up", "fallback" },
			["<C-f>"] = { "scroll_documentation_down", "fallback" },
		},
		completion = {
			-- `kind:Function` is a filter, not a call, so no "()" after it.
			accept = { auto_brackets = { blocked_filetypes = { "snacks_picker_input" } } },
			list = {
				-- Nothing is selected until you move to it, and moving to it
				-- does not rewrite the buffer underneath you.
				selection = { preselect = false, auto_insert = false },
			},
			-- Borderless menu and docs: blink otherwise inherits the global
			-- rounded winborder from core/options.lua, which looks heavy here.
			menu = { border = "none" },
			documentation = { auto_show = true, window = { border = "none" } },
		},
		sources = {
			-- Deliberately not blink's default set, which also adds `path` and
			-- `buffer`. Completion here is the language server, one AI backend,
			-- and the hand-written snippets under <config>/snippets.
			-- Re-evaluate toggles for each completion without overriding provider availability checks.
			default = function()
				if vim.g.ai_completion_disabled or vim.b.ai_completion_disabled then
					return { "lsp", "snippets" }
				end
				return default_sources
			end,
			-- Picker search boxes only get kind-filter completion, never LSP/AI.
			per_filetype = { snacks_picker_input = { "picker_kinds" } },
			providers = {
				picker_kinds = { name = "Kinds", module = "dotfiles.ui.picker_kinds" },
				snippets = {
					opts = {
						-- No friendly-snippets dependency: this provider reads
						-- only what is checked in under `search_paths`. Left at
						-- its default `true`, blink would scan every runtime
						-- path for a `friendly.snippets` directory on every
						-- reload and find nothing.
						friendly_snippets = false,
						-- The blink default, spelled out because nvim-scissors
						-- (plugins/editor/scissors.lua) writes to the same
						-- directory and the two have to agree.
						search_paths = { vim.fn.stdpath("config") .. "/snippets" },
					},
				},
				copilot = {
					name = "copilot",
					module = "blink-copilot",
					async = true,
					-- Copilot returns long multi-line strings, which fuzzy-match
					-- poorly against a short prefix and would otherwise rank
					-- below every LSP symbol. This is the knob to lower if
					-- Copilot starts crowding the menu.
					score_offset = 100,
				},
				-- The local alternative to Copilot (plugins/tools/minuet.lua).
				minuet = {
					name = "minuet",
					module = "minuet.blink",
					async = true,
					-- Matches minuet's own request timeout, so blink does not drop
					-- a completion the model is still generating.
					timeout_ms = 3000,
					-- Same ranking reason as Copilot: long multi-line items lose
					-- to short LSP symbols on fuzzy score alone.
					score_offset = 100,
				},
			},
		},
	},
}
