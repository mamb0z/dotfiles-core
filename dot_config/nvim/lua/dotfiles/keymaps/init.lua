-- The always-live key layer: every binding that exists from startup, in one place.
--
-- Two kinds deliberately live elsewhere. Keys whose only job is to load a
-- plugin on first press are in keymaps/specs.lua, where lazy.nvim reads them.
-- Buffer-local maps and modal (which-key mode) heads belong to the module that owns the
-- runtime object they act on -- an LSP attach, a gitsigns handle, a diff
-- session -- because nothing can bind them before that owner exists.
vim.g.mapleader = " "

local map = vim.keymap.set
-- Project, session and project-wide LSP modules come from project-manager.nvim.
local problems = require("project-manager.lsp.diagnostics")
local project_pickers = require("project-manager.picker")
-- New windows and root terminals moved from the picker module to launch.
local project_launch = require("project-manager.launch")
local project_info = require("project-manager.info")
local project_reset = require("project-manager.reset")
local project_state = require("project-manager.state")
local project_root = require("project-manager.root")
-- These keys do nothing until a project is open.
local function project_map(mode, lhs, callback, desc) map(mode, lhs, project_state.only(callback), { desc = desc }) end

-- Yank context. Keep the prefix unmapped so complete shortcuts never wait.
for key, target in pairs({
	p = { "project", "project path" },
	r = { "relative", "relative file path" },
	a = { "absolute", "absolute file path" },
	n = { "filename", "filename" },
	c = { "commit", "Git HEAD commit" },
	b = { "branch", "Git branch name" },
}) do
	map("n", "<leader>y" .. key, function() require("dotfiles.core.yank").copy(target[1]) end, {
		desc = "Yank " .. target[2],
	})
end

-- basics
map("i", "jk", "<Esc>", { desc = "Exit insert mode with jk" })
-- No visual-mode `jk`: there, both halves are motions, so any run of `j`
-- ending in a `k` inside timeoutlen drops the selection instead of moving
-- up a line. `q` below, plain <Esc>, and re-pressing v/V all leave visual
-- mode without that. Insert mode keeps `jk`, where neither key is a motion.
map("t", "<C-Space>", [[<C-\><C-n>]], { desc = "Exit terminal mode" })
map("v", "q", "<Esc>", { desc = "Exit visual mode with q" })
-- File buffers wrap (see core/options.lua), so bare j/k move by screen line; a count (5j, and
-- relative-number jumps) still moves by real lines.
map({ "n", "x" }, "j", "v:count == 0 ? 'gj' : 'j'", { expr = true, silent = true, desc = "Down (screen line)" })
map({ "n", "x" }, "k", "v:count == 0 ? 'gk' : 'k'", { expr = true, silent = true, desc = "Up (screen line)" })
-- <C-e>/<C-y> scroll a tenth of the window; Snacks.scroll animates them. An
-- explicit count keeps Vim's line-count meaning.
for lhs, desc in pairs({ ["<C-e>"] = "Scroll down a tenth", ["<C-y>"] = "Scroll up a tenth" }) do
	local function scroll()
		return (vim.v.count > 0 and "" or math.max(1, math.floor(vim.api.nvim_win_get_height(0) / 10))) .. lhs
	end
	map({ "n", "x" }, lhs, scroll, { expr = true, desc = desc })
end

-- Mouse back/forward buttons walk the jumplist, like a browser. Quick repeat presses
-- arrive as separate multi-click keys, so those are mapped too or they would be dropped.
for _, clicks in ipairs({ "", "2-", "3-", "4-" }) do
	map("n", "<" .. clicks .. "X1Mouse>", "<C-o>", { desc = "Jump back" })
	map("n", "<" .. clicks .. "X2Mouse>", "<C-i>", { desc = "Jump forward" })
end

-- Keep native centering on zz; silently ignore fold toggles outside folds.
map("n", "za", function()
	if vim.fn.foldlevel(vim.fn.line(".")) > 0 then vim.cmd("normal! za") end
end, { desc = "Toggle fold" })

-- Panels that own their own teardown. Closing their windows directly would
-- leave dapui and neotest believing they are still open, so both <leader>vc and
-- the project reset go through this.
local function close_panels()
	require("dotfiles.ui.explorer").close_all()
	-- Let loaded owners tear down their panels without loading plugins on reset.
	if package.loaded["dotfiles.ui.dap"] or package.loaded.dapui then require("dotfiles.ui.dap").close() end
	local neotest = package.loaded.neotest
	-- Neotest can be loaded before its summary consumer is registered.
	if neotest and neotest.summary then neotest.summary.close() end
end

-- Pickers. `fz`, `fw`, and `ft` are project-only, since a directory-wide search needs
-- a directory to be meaningful. `fS` queries all active project servers in
-- project mode, and the buffer's servers in file-only mode. `ff` and `fg` also
-- recognize a marker root around a directly opened file; `ff` alone falls back
-- to that file's parent when no project marker exists.
-- fff owns file and text search; Snacks remains the picker for buffers, symbols,
-- history, diagnostics, projects, and plugin-specific sources.
if not vim.g.nvim_preview then
	local function file_search_width(columns)
		-- Keep file-only results near 90 columns without overflowing smaller screens.
		return math.min(0.8, 90 / columns)
	end

	local function fff_at(root)
		-- fff snapshots cwd when its config module first loads, which can precede
		-- auto-session's project restore. Seed the intended root before fff's
		-- native index initializes to avoid racing a home scan with this one.
		require("fff.conf").get().base_path = root
		return require("fff")
	end

	map("n", "<leader>ff", function()
		local root = project_root.file_search()
		if not root then return end
		-- File results carry no preview, so keep the list compact instead of two-pane.
		local layout = { width = file_search_width }
		fff_at(root).find_files({ cwd = root, preview = { enabled = false }, layout = layout })
	end, { desc = "Find Files" })
	map("n", "<leader>fg", function()
		local root = project_root.project_search()
		if root then fff_at(root).live_grep({ cwd = root }) end
	end, { desc = "Grep project" })
	project_map({ "n", "x" }, "<leader>fw", function()
		local root = project_root.current()
		fff_at(root).live_grep_under_cursor({ cwd = root })
	end, "Find word/selection in project")
	project_map("n", "<leader>fz", function()
		local root = project_root.current()
		fff_at(root).live_grep({ cwd = root, grep = { modes = { "fuzzy", "plain" } } })
	end, "Fuzzy grep project")
	map("n", "<leader>fu", function() Snacks.picker.undo() end, { desc = "Find undo history" })
	-- Both keys use the standard buffer picker; Harpoon has its own menu.
	map("n", "<leader>fb", function() Snacks.picker.buffers() end, { desc = "Find open buffers" })
	map("n", "<leader>`", function() Snacks.picker.buffers() end, { desc = "Search open buffers" })
	map("n", "<leader>/", function() Snacks.picker.lines() end, { desc = "Search lines in buffer" })
	-- Moves the symbol-picker cursor to the next row (dir 1) or previous row
	-- (dir -1) that actually matched, wrapping around once; parent rows kept
	-- only for context are skipped.
	local function symbol_match_jump(picker, dir)
		local list = picker.list
		local count = list:count()
		for step = 1, count do
			local idx = (list.cursor - 1 + dir * step) % count + 1
			local item = list:get(idx)
			if item and not item.child_match_only then
				list:_move(idx, true)
				return
			end
		end
	end
	-- Document order hides match quality, so start on the best-scoring row;
	-- ties follow Snacks' default order: shorter text, then document order.
	local function select_best_symbol(picker)
		local best, best_idx
		for idx = 1, picker.list:count() do
			local item = picker.list:get(idx)
			if item and not item.child_match_only then
				local better = not best
					or item.score > best.score
					or (item.score == best.score and #item.text < #best.text)
				if better then
					best, best_idx = item, idx
				end
			end
		end
		if best_idx then picker.list:view(best_idx) end
	end
	-- Both windows use the same actions. The input also listens in insert mode.
	local symbol_keys = {
		["<c-j>"] = "next_match",
		["<c-k>"] = "prev_match",
		["<c-s-j>"] = "list_down",
		["<c-s-k>"] = "list_up",
	}
	local input_keys = vim.tbl_map(function(action) return { action, mode = { "i", "n" } } end, symbol_keys)
	map("n", "<leader>s", function()
		local symbol_picker
		-- LuaLS reports table entries as variables, objects, arrays, and keys, so
		-- include every symbol kind instead of hiding most of the document tree.
		-- Keep each match's enclosing symbols visible while filtering. Set on the
		-- matcher, not the source's `keep_parents`, which also turns sorting off
		-- and so lists the parents upside down (deepest first, child last);
		-- sorting by `idx` (document order) keeps the tree the right way up.
		symbol_picker = Snacks.picker.lsp_symbols({
			matcher = {
				keep_parents = true,
				on_done = function(matcher)
					local picker = symbol_picker
					if not picker or picker.closed then return end
					if matcher:empty() then
						-- Snacks keeps the last search's context marks when the filter is
						-- cleared, which would make <C-j>/<C-k> skip real symbols.
						for _, item in ipairs(picker.finder.items) do
							item.child_match_only = false
						end
						return
					end
					-- Snacks selects the first match right after this callback, so wait
					-- for that before moving; a newer search makes its own selection.
					local tick = matcher.tick
					vim.schedule(function()
						if not picker.closed and matcher.tick == tick and not matcher:running() then
							select_best_symbol(picker)
						end
					end)
				end,
			},
			sort = { fields = { "idx" } },
			filter = { default = true, lua = true },
			-- <C-j>/<C-k> hop between real matches, skipping the parent rows that
			-- keep_parents adds only as context (marked child_match_only);
			-- <C-S-j>/<C-S-k> keep plain row-by-row movement through everything.
			actions = {
				next_match = function(picker) symbol_match_jump(picker, 1) end,
				prev_match = function(picker) symbol_match_jump(picker, -1) end,
			},
			win = { input = { keys = input_keys }, list = { keys = symbol_keys } },
		})
	end, { desc = "Find symbols in file" })
	-- Uppercase S keeps workspace symbols beside the document-symbol picker.
	map("n", "<leader>S", function() require("project-manager.lsp.symbols").open() end, {
		desc = "Find symbols in workspace",
	})
	map("n", "<leader>fr", function() Snacks.picker.recent() end, { desc = "Recent files" })
	map("n", "<leader>e", function() require("dotfiles.ui.explorer").toggle() end, { desc = "View: Explorer" })
	map("n", "<leader>vc", close_panels, { desc = "View: Code (close all)" })
end

-- LSP (gd, rename, code_action are in lsp/common.lua on_attach)
map("n", "<leader>lc", "<Cmd>cclose<CR>", { desc = "Close quickfix window" })
map("n", "<leader>ld", function() vim.diagnostic.open_float({ scope = "line" }) end, { desc = "Open diagnostic float" })
-- The built-in ]d and [d mappings honor counts such as 3]d.
map("n", "<leader>lh", function()
	-- Toggling hints here must not change unrelated buffers or future attachments.
	local filter = { bufnr = vim.api.nvim_get_current_buf() }
	vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled(filter), filter)
end, { desc = "Toggle inlay hints" })
-- Buffer problems are the more frequent lookup, so they get the lowercase key.
map("n", "<leader>vp", problems.show_buffer, { desc = "View: Problems (buffer)" })
project_map("n", "<leader>vP", problems.show_workspace, "View: Problems (project)")
map("n", "<leader>vq", function() Snacks.picker.qflist() end, { desc = "View: Quickfix" })
project_map("n", "<leader>vr", problems.refresh_workspace, "View: Refresh Problems")
map("n", "<leader>ud", function() vim.diagnostic.enable(not vim.diagnostic.is_enabled()) end, {
	desc = "Toggle diagnostics",
})

-- Flip only the chosen scope so a buffer pause survives a global re-enable.
local function flip(scope, flag)
	local state = scope == "buffer" and vim.b or vim.g
	state[flag] = not state[flag]
	return state[flag]
end

for lhs, scope in pairs({ ["<leader>uf"] = "buffer", ["<leader>uF"] = "global" }) do
	map("n", lhs, function()
		local disabled = flip(scope, "disable_autoformat")
		vim.notify("Autoformat (" .. scope .. "): " .. (disabled and "off" or "on"))
	end, { desc = "Toggle autoformat (" .. scope .. ")" })
end

if not vim.g.nvim_preview then
	for lhs, scope in pairs({ ["<leader>ua"] = "buffer", ["<leader>uA"] = "global" }) do
		map("n", lhs, function()
			if not vim.g.ai_completion then
				return vim.notify("AI completion is off; launch with NVIM_AI_COMPLETION=copilot to use it")
			end
			local disabled = flip(scope, "ai_completion_disabled")
			-- Hide suggestions after the scope flag changes so Blink sees the new state.
			require("blink.cmp").hide()
			vim.notify("AI completion (" .. scope .. "): " .. (disabled and "off" or "on"))
		end, { desc = "Toggle AI completion (" .. scope .. ")" })
	end
end

-- File buffers wrap by default; this flips it for the current window only, e.g. for
-- wide tables or logs. linebreak/breakindent stay set and apply when it's on.
map("n", "<leader>uw", function()
	vim.wo.wrap = not vim.wo.wrap
	-- Store the preference by buffer so switching files cannot reset this window's choice.
	local overrides = vim.w.dotfiles_wrap_overrides or {}
	overrides[tostring(vim.api.nvim_get_current_buf())] = vim.wo.wrap
	vim.w.dotfiles_wrap_overrides = overrides
end, { desc = "Toggle word wrap" })
-- Sticky scroll can crowd short windows; flip it off without leaving the buffer.
map("n", "<leader>uc", "<cmd>TSContext toggle<cr>", { desc = "Toggle sticky context" })
-- [c is taken by diff/hunk motions, so the context jump lives on [x.
map("n", "[x", function() require("treesitter-context").go_to_context(vim.v.count1) end, {
	desc = "Jump to sticky context",
})
map("n", "[p", function()
	local ok, aerial = pcall(require, "aerial")
	local found, symbols = pcall(function() return ok and aerial.get_location(false) end)
	if found and symbols and #symbols > 1 then return aerial.prev_up() end
	-- With no outline to climb, fall back to Vim's own section motion.
	vim.cmd("normal! [[")
end, { desc = "Parent symbol" })

-- Split navigation
for key, side in pairs({ h = "left split", l = "right split", k = "split above", j = "split below" }) do
	map("n", "<C-" .. key .. ">", "<C-w>" .. key, { desc = "Move to " .. side })
	-- A terminal has to leave insert mode before it can run the window command.
	map("t", "<C-" .. key .. ">", [[<C-\><C-n><C-w>]] .. key, { desc = "Move to " .. side })
end
-- <leader>w enters a resize mode (ui/modal.lua, which replaced the Hydra):
-- h/l/j/k or the arrows repeat in steps of 10 until q or <Esc>.
local function resize(command)
	return function() vim.cmd(command) end
end
local function heads()
	return {
		{ "h", resize("vertical resize -10"), desc = "narrower" },
		{ "<Left>", resize("vertical resize -10"), desc = "narrower" },
		{ "l", resize("vertical resize +10"), desc = "wider" },
		{ "<Right>", resize("vertical resize +10"), desc = "wider" },
		{ "j", resize("resize -10"), desc = "shorter" },
		{ "<Down>", resize("resize -10"), desc = "shorter" },
		{ "k", resize("resize +10"), desc = "taller" },
		{ "<Up>", resize("resize +10"), desc = "taller" },
		{ "=", resize("wincmd ="), desc = "equalize" },
	}
end
map("n", "<leader>w", require("dotfiles.ui.modal").new("<F33>", "Resize splits", heads), { desc = "Resize splits" })

local opts = { noremap = true, silent = true }

-- Harpoon owns the curated file list. Snacks closes buffers without collapsing
-- the window layout; preview mode remains a single file.
if not vim.g.nvim_preview then map("n", "<leader>q", function() Snacks.bufdelete() end, { desc = "Close buffer" }) end

-- Project management. auto-session owns the cwd: its session list is keyed on
-- directory + git branch, so the session picker *is* the project picker, and it
-- restores the buffers and layout rather than only changing directory.
--
-- <leader>p is a prefix rather than the picker itself: everything under it acts
-- on the project as a whole, where the f group finds things inside one. Nothing
-- here is a second spelling of an f-group key -- ff, fg, fS and ft are already
-- project-rooted. plugins/editor/which-key.lua names the group for which-key; the `Project:`
-- desc prefix is what labels each entry under it.
--
-- The whole group is off in preview mode, where the window is one read-only
-- file in a float: restoring a session into it is nothing anyone wants.
if not vim.g.nvim_preview then
	-- Keep project restoration behind one explicit picker instead of inferring it from the current file.
	map("n", "<leader>pp", project_pickers.projects, { desc = "Project: Switch" })
	-- Open folders through the same Yazi chooser used by the dashboard.
	-- The directory picker confirms into the active editor window.
	map("n", "<leader>po", project_pickers.open_directory, { desc = "Project: Open directory here" })
	-- The dashboard no longer has a project screen to delete sessions from; <Tab> selects several here.
	map("n", "<leader>pd", project_pickers.delete_sessions, { desc = "Project: Delete sessions" })
	map("n", "<leader>pi", project_info.show, { desc = "Project: Info" })
	map("n", "<leader>pl", function() require("project-manager.lsp.servers").toggle() end, {
		desc = "Project: Toggle automatic LSP startup",
	})
	project_map("n", "<leader>pr", function()
		close_panels()
		project_reset.reset()
	end, "Project: Reset workspace")
	map("n", "<leader>pn", project_launch.new_window, { desc = "Project: New window" })
	map("n", "<leader>pt", project_launch.terminal, { desc = "Project: Terminal at root" })
end

-- Splits
map("n", "<leader>|", "<cmd>vsplit<CR>", { desc = "Split vertical" })
map("n", "<leader>\\", "<cmd>split<CR>", { desc = "Split horizontal" })
map("n", "<leader>x", "<C-w>c", { desc = "Close split" })
map("n", "<leader>X", "<Cmd>tabclose<CR>", { desc = "Close tab page" })
map("n", "<leader><Tab>", "<Cmd>tabnext<CR>", { desc = "Next tab page" })
map("n", "<leader><S-Tab>", "<Cmd>tabprevious<CR>", { desc = "Previous tab page" })
-- Shift+1-9 goes to that tab number, as typed on a US keyboard. The plain numbers are
-- Harpoon marks, and Alt+number switches desktop workspaces.
for number, key in ipairs({ "!", "@", "#", "$", "%", "^", "&", "*", "(" }) do
	map("n", "<leader>" .. key, function()
		-- Do nothing when there is no such tab, rather than showing an error.
		if number <= vim.fn.tabpagenr("$") then vim.cmd.tabnext(number) end
	end, { desc = "Go to tab " .. number })
end

-- Preserve native macro recording in the editor and pager-style quit in preview.
if vim.g.nvim_preview then
	map("n", "q", ":qa<CR>", { desc = "Quit preview" })
else
	-- Esc clears cursors in this buffer so Ctrl-L stays available for split navigation.
	map(
		"n",
		"<Esc>",
		"<Cmd>nohlsearch<CR>"
			.. '<Cmd>lua vim.api.nvim_buf_clear_namespace(0, vim.api.nvim_create_namespace("nvim.multicursor"), 0, -1)<CR>'
			.. "<Esc>",
		{ desc = "Clear search highlighting and multicursors" }
	)
end

map("i", "<A-Left>", "<C-o>b", opts) -- back one word
map("i", "<A-Right>", "<C-o>w", opts) -- forward one word

-- Reuse the whole-review tab; pressing the same shortcut there switches its layout.
map("n", "<leader>gD", function()
	local review = require("dotfiles.ui.codediff")
	local tab = review.find_review()
	if not tab then
		vim.cmd("CodeDiff")
	elseif tab == vim.api.nvim_get_current_tabpage() then
		review.toggle_layout()
	else
		vim.api.nvim_set_current_tabpage(tab)
	end
end, { desc = "CodeDiff review" })
map("n", "<leader>gd", "<cmd>CodeDiff file HEAD<CR>", { desc = "CodeDiff current file" })
-- Scroll every uncommitted change in one read-only tab; CodeDiff shows only one file at a time.
map("n", "<leader>gu", function()
	-- Pressing it again inside the diff must keep that repository, since a terminal has no file to find it from.
	local previous = vim.t.unified_diff
	local root = previous and previous.root or vim.fs.root(0, ".git")
	if not root then return vim.notify("Not in a git repository", vim.log.levels.WARN) end
	if vim.fn.executable("delta") == 0 then return vim.notify("delta is not installed", vim.log.levels.WARN) end
	-- Check first so a clean repository shows a message instead of an empty tab.
	local status = vim.system({ "git", "diff", "--quiet", "HEAD" }, { cwd = root }):wait().code
	if status == 0 then return vim.notify("No uncommitted changes", vim.log.levels.INFO) end
	if status ~= 1 then return vim.notify("Git could not compare against HEAD", vim.log.levels.WARN) end
	-- A repeat press replaces the old output instead of stacking tabs.
	if previous and vim.api.nvim_buf_is_valid(previous.buf) then
		vim.api.nvim_buf_delete(previous.buf, { force = true })
	end
	vim.cmd.tabnew()
	local buf = vim.api.nvim_get_current_buf()
	vim.t.unified_diff = { root = root, buf = buf }
	vim.t.tabname = "DiffAll"
	-- Without delta's pager, normal Neovim scrolling, search and yank work on the whole diff.
	vim.fn.jobstart("git diff HEAD | delta --paging=never", { term = true, cwd = root })
	-- Keep as much of a long diff as the terminal allows, but leave it out of the buffer list.
	vim.bo[buf].scrollback = 100000
	vim.bo[buf].buflisted = false
	-- Closing only the tab would leave the finished terminal in memory; deleting it closes both.
	map("n", "q", function() vim.api.nvim_buf_delete(buf, { force = true }) end, { buffer = buf, desc = "Close diff" })
end, { desc = "Git all changes (unified)" })
map("n", "<leader>gc", function()
	if vim.t.codediff_view then vim.cmd("CodeDiff") end
end, { desc = "CodeDiff close" })
map("n", "<leader>gh", function()
	if vim.api.nvim_buf_get_name(0) ~= "" then vim.cmd("CodeDiff history %") end
end, { desc = "Git file history" })
-- Keep the visual range so history follows only the selected lines.
map("x", "<leader>gh", ":CodeDiff history<CR>", { desc = "Git selected-line history" })

map("n", "<leader>Q", "<cmd>qa<CR>", { noremap = true, silent = true, desc = "Quit Neovim" })

-- Yazi file manager
map({ "n", "v" }, "<leader>E", "<cmd>Yazi<cr>", { desc = "Open yazi at current file" })
map("n", "<c-up>", "<cmd>Yazi toggle<cr>", { desc = "Resume last yazi session" })

-- Todo-comments. The source registers itself with Snacks.picker on setup.
local function find_todos() Snacks.picker.todo_comments({ cwd = project_root.current() }) end
project_map("n", "<leader>ft", find_todos, "Find TODOs in project")
map("n", "]t", function() require("todo-comments").jump_next() end, { desc = "Next TODO" })
map("n", "[t", function() require("todo-comments").jump_prev() end, { desc = "Previous TODO" })

-- Noice registers itself as a Snacks picker source when both are loaded, so
-- this searches the full pre-route message stream -- including messages the
-- noice routes skip, which never reach the Snacks notifier history below.
map("n", "<leader>n", function()
	local ok, picker = pcall(require, "snacks.picker")
	-- Noice registers its source at runtime, after snacks' own type has
	-- enumerated the built-in ones, so this read is not on the declared list.
	---@diagnostic disable-next-line: undefined-field
	if not ok or not picker.sources.noice then
		return vim.notify("Noice message picker is not available", vim.log.levels.WARN)
	end
	---@diagnostic disable-next-line: undefined-field
	picker.noice()
end, { desc = "Search all messages (noice)" })

-- Copy the full notification history to the clipboard. Not under <leader>.,
-- which snacks uses for the scratch buffer: a two-key binding below it makes
-- every scratch toggle wait out timeoutlen first.
map("n", "<leader>N", function()
	local ok, notifier = pcall(require, "snacks.notifier")
	if not ok then return vim.notify("Snacks notifier is not available", vim.log.levels.WARN) end

	local history = notifier.get_history()
	local lines = {}
	for _, entry in ipairs(history) do
		local title = entry.title and entry.title ~= "" and entry.title or "notify"
		-- Embedded line breaks are already part of the notification text.
		vim.list_extend(lines, { string.format("[%s] %s", entry.level, title), entry.msg, "" })
	end

	if #lines == 0 then return vim.notify("No notifications to copy", vim.log.levels.INFO) end

	local text = table.concat(lines, "\n")
	vim.fn.setreg("+", text)
	vim.fn.setreg('"', text)
	vim.notify(string.format("Copied %d notifications", #history), vim.log.levels.INFO)
end, { desc = "Copy all notifications to clipboard" })
