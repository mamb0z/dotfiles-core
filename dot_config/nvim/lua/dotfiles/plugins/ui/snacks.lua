-- Select the clicked item without entering the list. Snacks opens files
-- from its selection, even when another window has keyboard focus.
local explorer_click = vim.schedule_wrap(function(picker, row)
	if picker.closed or row == 0 then
		return
	end
	local list = picker.list
	local idx = list:row2idx(row)
	local item = list:get(idx)
	if not item then
		return
	end
	if picker.input.filter.meta.searching then
		-- Reveal the search hit without Snacks focusing the tree.
		picker.input:set("", "")
		picker.input.filter.meta.searching = false
		require("snacks.explorer.actions").update(picker, { target = item.file, refresh = true })
	else
		list:view(idx)
		picker:action("confirm")
	end
end)

local function setup_explorer_mouse()
	-- Snacks rewrites the list on scroll. Paint the hovered row on each
	-- redraw so it stays under the pointer without changing the selection.
	local ns = vim.api.nvim_create_namespace("explorer_mouse")
	local move = vim.keycode("<MouseMove>")
	local win, line
	vim.api.nvim_set_decoration_provider(ns, {
		on_win = function(_, w, buf)
			if w == win and (vim.api.nvim_buf_get_lines(buf, line - 1, line, false)[1] or "") ~= "" then
				vim.api.nvim_buf_set_extmark(buf, ns, line - 1, 0, {
					end_row = line,
					hl_group = "SnacksPickerListCursorLine",
					hl_eol = true,
					ephemeral = true,
				})
			end
			return false
		end,
	})

	-- Own the whole gesture so neither drags nor repeat clicks steal focus.
	local events = {}
	for _, prefix in ipairs({ "", "2-", "3-", "4-" }) do
		for _, event in ipairs({ "LeftMouse", "LeftDrag", "LeftRelease" }) do
			events[vim.keycode("<" .. prefix .. event .. ">")] = event
		end
	end
	local held, row
	vim.on_key(function(key)
		if key == move then
			local m = vim.fn.getmousepos()
			local target = m.line > 0 and vim.b[vim.api.nvim_win_get_buf(m.winid)].snacks_explorer and m.winid
			if target ~= win or (win and m.line ~= line) then
				local old, previous = win, line
				win, line = target, m.line
				if old and vim.api.nvim_win_is_valid(old) then
					vim.api.nvim__redraw({ win = old, range = { previous - 1, previous } })
				end
				if win then
					vim.api.nvim__redraw({ win = win, range = { line - 1, line } })
				end
			end
			return
		end
		local event = events[key]
		if event == "LeftMouse" then
			local mouse = vim.fn.getmousepos()
			local picker = Snacks.picker.get({ source = "explorer" })[1]
			held = picker and mouse.winid == picker.list.win.win and picker
			row = key == vim.keycode("<LeftMouse>") and mouse.line
		end
		if not held or not event then
			return
		end
		if event == "LeftDrag" then
			row = nil
		elseif event == "LeftRelease" then
			local mouse = vim.fn.getmousepos()
			if mouse.winid == held.list.win.win and mouse.line == row then
				explorer_click(held, row)
			end
			held = nil
		end
		return ""
	end, ns)
end

return {
	"folke/snacks.nvim",
	priority = 1000,
	lazy = false,
	init = function()
		setup_explorer_mouse()
		vim.api.nvim_create_autocmd("BufWinEnter", {
			callback = function(event)
				if vim.bo[event.buf].filetype ~= "snacks_picker_input" then
					return
				end

				-- Picker windows inherit line numbers before Snacks applies its minimal style.
				vim.wo.number = false
				vim.wo.relativenumber = false
			end,
		})

		-- Snacks uses its filetype as the persistent scratch extension. Keep
		-- the files as .md, then normalize the buffer to Neovim's canonical
		-- markdown filetype when it opens.
		vim.api.nvim_create_autocmd("FileType", {
			pattern = "md",
			callback = function(event)
				vim.bo[event.buf].filetype = "markdown"
			end,
		})

		-- The dashboard is a menu, so hide the block cursor Snacks parks on the
		-- selected key. A cursor highlight with blend=100 makes the TUI hide the
		-- cursor (:h tui-cursor-shape). Normal mode only, so `:` still shows one.
		-- The entry is appended and removed rather than saving/restoring the whole
		-- option, because smear-cursor splices its own hide group into guicursor
		-- the same way and a stale restore would clobber it.
		local hidden_cursor = ",n:block-DashboardHiddenCursor"
		-- One idempotent check of the current buffer replaces the separate
		-- hide-on-enter and show-on-leave handlers: entering any other buffer
		-- brings the cursor back.
		local function sync_dashboard_cursor()
			local hide = vim.bo.filetype == "snacks_dashboard" and vim.bo.buftype ~= "terminal"
			local current = vim.o.guicursor
			local present = current:find(hidden_cursor, 1, true) ~= nil
			-- Re-set even when the entry is already in guicursor: a colorscheme
			-- switch on the dashboard clears the group while the entry stays.
			if hide then
				vim.api.nvim_set_hl(0, "DashboardHiddenCursor", { blend = 100, nocombine = true })
			end
			if hide ~= present then
				vim.o.guicursor = hide and current .. hidden_cursor or current:gsub(vim.pesc(hidden_cursor), "")
			end
		end
		-- ColorScheme too, so `:colorscheme` run from the dashboard re-hides it.
		vim.api.nvim_create_autocmd({ "BufEnter", "ColorScheme" }, {
			desc = "Hide the cursor only while the dashboard is focused",
			callback = sync_dashboard_cursor,
		})
		-- Snacks sets the dashboard filetype under eventignore=all, after the
		-- buffer is already entered, so neither FileType nor that first BufEnter
		-- sees it; its own Opened event covers the first show.
		vim.api.nvim_create_autocmd("User", {
			pattern = "SnacksDashboardOpened",
			desc = "Hide the cursor when the dashboard opens",
			callback = sync_dashboard_cursor,
		})
		-- Snacks closes lazygit and other auto-close terminals from inside its
		-- own TermClose handler, where nested autocmds are off, so landing back
		-- on the dashboard fires no BufEnter. Check once the float is gone.
		vim.api.nvim_create_autocmd("TermClose", {
			desc = "Hide the cursor when a terminal closes back onto the dashboard",
			callback = function()
				vim.schedule(sync_dashboard_cursor)
			end,
		})
	end,
	---@type snacks.Config
	opts = {
		bigfile = { enabled = true },
		notifier = {
			enabled = true,
			-- FFF already refuses the unsafe home scan; do not surface that expected refusal.
			filter = function(notification)
				return notification.msg
					~= "FFF: Refusing to index home directory. Set enable_home_dir_scanning = true to override."
			end,
			timeout = 1500,
			width = { min = 10, max = 0.4 },
			icons = {
				trace = "✎ ",
			},
		},
		dashboard = {
			enabled = not vim.g.nvim_preview,
			-- Recent Files rows read relative to the cwd.
			formats = {
				file = function(item, ctx)
					return require("dotfiles.ui.dashboard_header").format_file(item, ctx)
				end,
			},
			-- The home view lives in ui/dashboard.lua; Snacks resolves this function
			-- on every render, so the project list stays current.
			-- Snacks drops pane 2 below the keys when the window is too narrow.
			sections = {
				function()
					return require("dotfiles.ui.dashboard").sections()
				end,
			},
		},
		explorer = {
			enabled = not vim.g.nvim_preview,
			replace_netrw = false,
		},
		indent = {
			enabled = true,

			animate = {
				style = "up",
				duration = {
					total = 15,
				},
			},
		},
		input = { enabled = true },
		picker = {
			enabled = true,
			-- <C-.> is the chord this config used under Telescope. It toggles
			-- *ignored* rather than hidden, matching `.` in the explorer:
			-- hidden is on by default in every file source below, so
			-- gitignored files are the only thing left worth revealing. It
			-- cannot be `.` here the way it is in the explorer -- these
			-- pickers open focused on the input, where a `.` has to stay a
			-- literal character. Snacks' own <a-h>/<a-i> stay bound for both
			-- directions, and <C-.> needs the kitty keyboard protocol to
			-- arrive at all, which Neovim turns on under TERM=xterm-kitty --
			-- <a-i> is the fallback anywhere it does not.
			win = {
				input = { keys = { ["<c-.>"] = { "toggle_ignored", mode = { "i", "n" } } } },
				list = { keys = { ["<c-.>"] = "toggle_ignored" } },
				-- Keep the Lines preview from copying the underlying file’s breadcrumbs.
				preview = { wo = { winbar = "" } },
			},
			sources = {
				-- Buffers use Snacks defaults now that Harpoon marks have their own menu.
				-- hidden has to be set per-source: a source's own config merges
				-- *after* the global picker opts (config/init.lua orders them
				-- defaults, user, source, call-site), so a top-level
				-- `hidden = true` would lose to the `hidden = false` Snacks sets
				-- on `files` itself. `grep` declares no default and would take a
				-- global one, but is spelled out so both read the same way. Each
				-- excludes .git on its own (files passes fd -E .git, grep passes
				-- rg --glob=!.git), so this surfaces real dotfiles without the
				-- object store -- 24 files rather than 493, measured in this
				-- repo. `smart` needs no entry: config.multi merges
				-- opts.sources[name] into each leg, so its files leg picks this
				-- up. Deliberately NOT set on `buffers`, where `hidden` is an
				-- unrelated option -- unlisted buffers, not dotfiles.
				grep = { hidden = true },
				explorer = {
					-- Dotfiles are the point of this machine, not an edge case:
					-- a chezmoi source tree is mostly .chezmoi* entries and the
					-- config dirs they render into. Snacks defaults this to false.
					-- Nothing excludes .git in the explorer (unlike the files
					-- source, which hardcodes -E .git), so it shows up here as one
					-- collapsed directory row -- add `exclude = { ".git" }` beside
					-- this if that row ever gets in the way.
					hidden = true,
					-- Dock the sidebar on the right so code keeps the left edge.
					-- Merges into the source's own `preset = "sidebar"`, which
					-- defaults to the left.
					-- 50 columns fits long Java class names in deep packages (default 40).
					-- The search box stays hidden: finding files is the file picker's job.
					layout = { hidden = { "input" }, layout = { position = "right", width = 50 } },
					-- Show nesting by indent alone, without guide lines. These are two spaces
					-- rather than empty to match the blank Snacks hardcodes under a last child;
					-- otherwise siblings would not line up.
					icons = { tree = { vertical = "  ", middle = "  ", last = "  " } },
					-- Halve that indent to one column per level, so deep packages fit.
					format = function(item, picker)
						local ret = Snacks.picker.format.file(item, picker)
						for _, chunk in ipairs(ret) do
							if chunk[2] == "SnacksPickerTree" then
								chunk[1] = chunk[1]:gsub("  ", " ")
							end
						end
						return ret
					end,
					actions = {
						close_explorer = function()
							require("dotfiles.ui.explorer").close()
						end,
					},
					win = {
						list = {
							keys = {
								["."] = "toggle_ignored",
								-- These would bring the hidden search box back. Without them
								-- `/` is Neovim's own search over the visible rows.
								["/"] = false,
								i = false,
								q = "close_explorer",
								["<C-q>"] = "close_explorer",
								Q = "close_explorer",
								["<leader>x"] = "close_explorer",
								["<C-w>c"] = "close_explorer",
								["<C-w>q"] = "close_explorer",
								-- Let the click handler discard repeats even when the list has focus.
								["<2-LeftMouse>"] = false,
							},
							-- Ignored files are the only thing left worth toggling
							-- now that hidden is on by default, so `.` is a second,
							-- more reachable spelling of Snacks' own I. Both stay
							-- bound, as does H for turning hidden back off. List
							-- window only. This overrides the Snacks default of
							-- `.` = explorer_focus (set_cwd to the directory under
							-- the cursor), leaving that unbound and its inverse
							-- `<BS>` still in place.
						},
					},
				},
				select = {
					focus = "list",
					layout = {
						layout = {
							width = 0.35,
							min_width = 48,
							max_width = 68,
							height = 4,
							min_height = 4,
						},
					},
				},
				-- A file list is read by its names, not its contents; the
				-- preview only narrows the column the names live in.
				--
				-- The two `hidden` keys here are unrelated: the source-level
				-- one is dotfiles, the layout-level one is which picker
				-- windows to leave out. Dotfiles are on -- fd is given
				-- -E .git either way, so a find never opens on .git objects --
				-- and gitignored files stay off until <C-.> asks for them.
				--
				-- This is the only `files` entry in this table. A second one
				-- higher up would not merge with it, it would replace it: Lua
				-- takes the last value for a duplicate key in a constructor.
				files = {
					hidden = true,
					layout = { preset = "vertical", hidden = { "preview" }, layout = { width = 0.45 } },
				},
			},
		},
		quickfile = { enabled = true },
		-- Replaces neoscroll: Snacks animates every scroll (<C-u>/<C-d>,
		-- <C-b>/<C-f>, zz/zt/zb, the <C-e>/<C-y> maps in keymaps/init.lua)
		-- without per-key mappings. It leaves mouse-wheel scrolls unanimated.
		scroll = {
			enabled = true,
			animate = { duration = { step = 10, total = 150 }, easing = "inOutSine" },
		},
		-- Scratch notes are persisted as ordinary files. Mark their buffers so
		-- project-aware features do not treat Snacks' storage directory as the
		-- active project when a scratch window receives focus.
		scratch = { ft = "md", win = { b = { snacks_scratch = true } } },
		scope = { enabled = true },
		-- comfy-line-numbers owns 'statuscolumn': it writes its own label
		-- column per window on every buffer/window enter, which would just
		-- overwrite whatever the Snacks statuscolumn had put there.
		statuscolumn = { enabled = false },
		words = { enabled = true },
		-- Zen darkens two separate things. The float's backdrop shades the
		-- screen behind the window, which is wanted. The `dim` toggle greys
		-- every line outside the cursor's own scope, which is not -- the
		-- buffer keeps its normal highlighting inside the zen column.
		-- `toggles` merges, so git_signs and mini_diff_signs stay hidden as
		-- upstream has them.
		zen = {
			toggles = { dim = false },
		},
	},
	-- A function, so importing this spec never loads the key data.
	keys = function()
		return require("dotfiles.keymaps.specs").snacks
	end,
}
