-- suppress routine LSP chatter so notifications stay reserved for actionable messages.
-- Noice is the router here; Snacks renders. Noice's `notify` view resolves its
-- backend to `{ "snacks", "notify" }` and nvim-notify is not installed, so every
-- surviving message is drawn by the Snacks notifier configured in plugins/ui/snacks.lua.
return {
	"folke/noice.nvim",
	event = "VeryLazy",
	dependencies = { "MunifTanjim/nui.nvim" },
	opts = {
		presets = {
			-- The Snacks notifier is compact and times out in 1.5s, which
			-- loses anything tall: stack traces, LSP error blobs, :lua output.
			-- Send those to a scrollable, yankable split instead.
			long_message_to_split = true,
			cmdline_output_to_split = true,
			-- K is mapped to vim.lsp.buf.hover and Noice owns that view; the
			-- default float is borderless against the base16 background.
			lsp_doc_border = true,
		},
		views = {
			-- The preset's view uses the "details" format, which prefixes every
			-- line with a counter, timestamp, and event name. Show the command
			-- on one line and its output on the next instead, keeping the
			-- timestamp so repeated commands in the split can be told apart.
			cmdline_output = {
				format = {
					"{date} ",
					{ "[cmd] ", hl_group = "Comment" },
					"{cmdline}",
					{ "\n[output] ", hl_group = "Comment" },
					"{message}",
				},
			},
		},
		-- blink.cmp drives cmdline completion itself, so Neovim never emits the
		-- popupmenu events this would render. Off to keep the nui views unloaded.
		popupmenu = { enabled = false },
		lsp = {
			-- Progress is a separate channel from the `kind = "message"` route
			-- below, and its `mini` view draws bottom-right while the Snacks
			-- notifier is top-right. jdtls is the noisy producer.
			progress = { enabled = false },
		},
		routes = {
			{
				filter = { event = "notify", find = "No results from textDocument/documentSymbol" },
				opts = { skip = true },
			},
			-- auto-session hardcodes this notify for picker, :AutoSession restore,
			-- and cwd/branch restores; it has no option to silence those paths.
			{ filter = { event = "notify", find = "^Restored session:" }, opts = { skip = true } },
			-- Keep server warnings and errors visible while suppressing informational chatter.
			{
				filter = {
					event = "lsp",
					kind = "message",
					["not"] = { any = { { warning = true }, { error = true } } },
				},
				opts = { skip = true },
			},
			-- Snacks pickers close themselves and warn when a finder comes back
			-- empty ("No results found for `todo_comments`" on <leader>ft, and
			-- the same for files/grep). That is the only feedback the picker
			-- gives, so explicitly retain it as a notification.
			{ filter = { event = "notify", find = "^No results" }, view = "notify" },
			-- Neovim 0.12 reports `:w` as a two-part progress message ("w path",
			-- then "NL, NB written"). It is emitted from the `:` cmdline, so the
			-- cmdline_output_to_split preset above caught it and opened a split
			-- on every save. User routes run before preset routes, so skipping
			-- it here wins; write errors are `emsg` and still get through.
			{ filter = { event = "msg_show", kind = "progress" }, opts = { skip = true } },
			-- Native warnings use Noice's normal routes; silence only specific known messages above.
		},
	},
}
