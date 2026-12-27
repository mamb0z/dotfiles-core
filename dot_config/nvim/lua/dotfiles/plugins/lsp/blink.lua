-- merge LSP and AI candidates into one completion UI with deliberate keys.

-- Startup selected the provider before lazy built the specs.
local ai_source = vim.g.ai_completion
-- The language server is the only source unless AI completion is enabled.
local lsp_sources = { "lsp" }
local default_sources = lsp_sources
if ai_source then default_sources = { "lsp", ai_source } end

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
		enabled = function() return vim.bo.filetype == "snacks_picker_input" and "force" or true end,
		-- Completion-menu keys are internal to blink, not part of the global layer.
		keymap = {
			-- Keep placeholder jumps for completions returned by language servers.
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
			-- Re-evaluate toggles for each completion without overriding provider availability checks.
			default = function()
				if vim.g.ai_completion_disabled or vim.b.ai_completion_disabled then return lsp_sources end
				return default_sources
			end,
			-- Picker search boxes only get kind-filter completion, never LSP/AI.
			per_filetype = { snacks_picker_input = { "picker_kinds" } },
			providers = {
				picker_kinds = { name = "Kinds", module = "dotfiles.ui.picker_kinds" },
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
			},
		},
	},
}
