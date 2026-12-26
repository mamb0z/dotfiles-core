-- Give each Sidekick agent a tab page of its own, and reopen those tabs with the
-- project's session.
local M = {}

local suspended = {}
local focused, stand_in

--- True when a file is open next to the agent; sidebars such as the explorer do not count.
local function has_file(tab)
	return vim.iter(vim.api.nvim_tabpage_list_wins(tab)):any(function(win)
		return vim.fn.win_gettype(win) == "" and vim.bo[vim.api.nvim_win_get_buf(win)].buftype == ""
	end)
end

--- One tab always has to remain, so when an agent's is the last one, bring back the
--- file used most recently, or an empty buffer.
local function open_last_file()
	local last
	for _, info in ipairs(vim.fn.getbufinfo({ buflisted = 1 })) do
		if vim.bo[info.bufnr].buftype == "" and (not last or info.lastused > last.lastused) then
			last = info
		end
	end
	vim.api.nvim_open_tabpage(last and last.bufnr or vim.api.nvim_create_buf(true, false), true, {})
end

--- Sidekick only offers splits and floats, so replace the window methods on one
--- agent's terminal.
function M.attach(terminal)
	local toggle = terminal.toggle

	-- tmux keeps the chat title an agent sets to itself. Pass it on for this session only;
	-- it stays off in tmux.conf so ordinary sessions do not rename the kitty window.
	local cmd = terminal.tool.cmd
	if cmd[1] == "tmux" then
		vim.list_extend(cmd, { ";", "set-option", "set-titles", "on" })
		vim.list_extend(cmd, { ";", "set-option", "set-titles-string", "#T" })
	end

	function terminal:open_win()
		if self:is_open() or not self.buf then
			return
		end
		-- Stay on the code tab here; Sidekick moves to the agent when focus is wanted.
		local tab = vim.api.nvim_open_tabpage(self.buf, false, {})
		self.win = vim.api.nvim_tabpage_get_win(tab)
		-- Sidekick finds the agent's window by these when scrolling back with the mouse.
		vim.w[self.win].sidekick_cli = self.tool
		vim.w[self.win].sidekick_session_id = self.id
		self:wo()
	end

	function terminal:toggle()
		-- From another tab the key should go to the open agent, not close it unseen.
		if self:is_open() and vim.api.nvim_win_get_tabpage(self.win) ~= vim.api.nvim_get_current_tabpage() then
			return self
		end
		return toggle(self)
	end

	-- The original closes only the agent's window. An explorer in the same tab then stayed
	-- behind on its own, and the last tab never closed, so the next open made a second one.
	function terminal:hide()
		if not self:is_open() then
			return self
		end
		local tab = vim.api.nvim_win_get_tabpage(self.win)
		local here = tab == vim.api.nvim_get_current_tabpage()
		if has_file(tab) then
			vim.api.nvim_win_close(self.win, true)
		else
			if #vim.api.nvim_list_tabpages() == 1 then
				open_last_file()
			elseif here and not pcall(vim.cmd.tabnext, "#") then
				vim.cmd.tabprevious()
			end
			vim.cmd(vim.api.nvim_tabpage_get_number(tab) .. "tabclose")
		end
		-- An agent can also close while the user is typing in another tab; leave that alone.
		if here then
			vim.cmd.stopinsert()
		end
		self.win = nil
		return self
	end

	function terminal:blur()
		if not self:is_focused() then
			return
		end
		-- Return to the tab the agent was opened from; with no such tab, stay put.
		pcall(vim.cmd.tabnext, "#")
		vim.cmd.stopinsert()
	end

	-- Sidekick's own keys call the original methods, so point them at the ones above.
	for _, key in pairs(terminal.opts.keys) do
		local action = key and key[2]
		if action == "hide" or action == "blur" then
			key[2] = function(self)
				self[action](self)
			end
		end
	end

	-- A picker used from the agent's tab opens its file in the agent's window. Hand that
	-- window over, or the file keeps the agent's look and closes when the agent is hidden.
	vim.api.nvim_create_autocmd("BufWinEnter", {
		group = terminal.group,
		callback = function(args)
			if vim.api.nvim_get_current_win() == terminal.win and vim.bo[args.buf].filetype ~= "sidekick_terminal" then
				vim.w.sidekick_cli = nil
				vim.w.sidekick_session_id = nil
				terminal.win = nil
			end
		end,
	})
end

--- The agent in this window and its project, for the status line in place of a file path.
function M.describe(win)
	local sidekick = package.loaded["sidekick.cli.terminal"]
	for _, terminal in pairs(sidekick and sidekick.terminals or {}) do
		if terminal.win == win then
			return terminal.tool.name .. " in " .. vim.fs.basename(terminal.cwd)
		end
	end
end

local TITLE_WIDTH, ROLL_MS, ROLL_PAUSE = 32, 200, 10
local redraw_pending = false

--- Roll a title too long for its tab. The width stays fixed so the other tabs do not move.
local function roll(terminal, title)
	if vim.fn.strchars(title) <= TITLE_WIDTH then
		return title
	end
	-- Claude animates the symbol in front while it works. Keep that in place, and do not
	-- let its changes send the text back to the start.
	local symbol, text = title:match("^([\128-\255]+ )(.+)$")
	symbol, text = symbol or "", text or title
	local now = vim.uv.now()
	if terminal.rolling_text ~= text then
		terminal.rolling_text, terminal.rolling_since = text, now
	end

	-- The status line redraws only once a second, too slow to roll smoothly. Each draw asks
	-- for the next one, so this stops by itself when no long title is showing.
	if not redraw_pending then
		redraw_pending = true
		vim.defer_fn(function()
			redraw_pending = false
			require("lualine").refresh({ place = { "statusline" } })
		end, ROLL_MS)
	end

	local loop = text .. "  ·  "
	-- Rest at the start of each pass so the beginning can be read.
	local step = math.floor((now - terminal.rolling_since) / ROLL_MS) % (vim.fn.strchars(loop) + ROLL_PAUSE)
	local offset = math.max(0, step - ROLL_PAUSE)
	return symbol .. vim.fn.strcharpart(loop .. loop, offset, TITLE_WIDTH - vim.fn.strchars(symbol))
end

--- The chat title the agent in this tab has set, or its name until it sets one.
--- Nil for tabs without an agent.
function M.title(tab)
	local sidekick = package.loaded["sidekick.cli.terminal"]
	for _, terminal in pairs(sidekick and sidekick.terminals or {}) do
		if terminal:is_open() and vim.api.nvim_win_get_tabpage(terminal.win) == tab then
			local title = terminal:buf_valid() and vim.b[terminal.buf].term_title or ""
			-- Neovim starts with the command as the title, and tmux with the computer's name.
			if title == "" or vim.startswith(title, "term://") or title == vim.uv.os_gethostname() then
				return terminal.tool.name
			end
			return roll(terminal, title)
		end
	end
end

--- The running terminal for one project's agent, clearing away any that has died.
local function find_terminal(name, cwd)
	for _, terminal in pairs(require("sidekick.cli.terminal").terminals) do
		if terminal.tool.name == name and terminal.cwd == cwd then
			-- Switching projects wipes the buffer slightly before its process ends.
			if terminal:is_running() and terminal:buf_valid() then
				return terminal
			end
			-- It failed to start and left its message up, or lost its buffer; start over.
			terminal:close()
		end
	end
end

--- Open, go to or hide this project's agent. Sidekick's own toggle looks only at the name,
--- so it stopped to ask whenever the same agent was still running for another project.
function M.toggle(name)
	local session = require("sidekick.cli.session")
	-- The agent must match the project selected for this keypress.
	local terminal = find_terminal(name, session.cwd())
	if terminal then
		terminal:toggle()
		if terminal:is_open() then
			terminal:focus()
		end
		return
	end

	local tool = require("sidekick.config").get_tool(name)
	if vim.fn.executable(tool.cmd[1]) == 0 then
		require("sidekick.cli.ui.select").on_missing(tool)
		return
	end
	-- Sidekick normally loads its tmux support while listing agents, which this skips.
	session.setup()
	-- tmux reattaches here if an earlier Neovim left this project's agent running.
	require("sidekick.cli.state").attach({ tool = tool }, { show = true })
end

--- Record which agent tabs were open. Saving hides them first, so read that list.
function M.capture()
	local tabs = {}
	for _, terminal in ipairs(suspended) do
		table.insert(tabs, { name = terminal.tool.name, cwd = terminal.cwd, focused = terminal == focused })
	end
	return { tabs = tabs }
end

local function restore_tab(tab)
	if type(tab) ~= "table" or type(tab.name) ~= "string" or type(tab.cwd) ~= "string" then
		return
	end
	local terminal = find_terminal(tab.name, tab.cwd)
	if terminal then
		terminal:open_win()
	else
		local sessions = require("sidekick.cli.session")
		sessions.setup()
		local tool = require("sidekick.config").tools()[tab.name]
		if not tool then
			return
		end
		local session = sessions.new({ tool = tab.name, cwd = tab.cwd })
		-- Only reopen a chat that is still running; after a reboot this would otherwise
		-- start a new, empty agent that nobody asked for.
		if vim.system({ "tmux", "has-session", "-t", "=" .. session.sid }):wait().code ~= 0 then
			return
		end
		require("sidekick.cli.state").attach({ tool = tool, session = session }, { show = true, focus = false })
		terminal = find_terminal(tab.name, tab.cwd)
	end
	return terminal
end

function M.restore(saved, on_restored)
	local tabs = type(saved.tabs) == "table" and saved.tabs or {}
	-- Let agents closed by a project switch finish closing before reopening any.
	vim.schedule(function()
		local active
		-- Each tab opens right after the current one, so go backwards to keep their order.
		for index = #tabs, 1, -1 do
			-- One agent failing to open must not stop the rest of the session.
			local ok, result = pcall(restore_tab, tabs[index])
			if not ok then
				vim.notify("Could not restore agent tab: " .. tostring(result), vim.log.levels.WARN)
			elseif result and tabs[index].focused then
				active = result
			end
		end
		if active then
			active:focus()
		end
		if on_restored then
			on_restored()
		end
	end)
end

--- A saved session cannot hold a live agent, so an open one would come back as an
--- empty tab. Close the tabs here and let capture() record them; the agents keep running.
function M.suspend_for_save()
	suspended, focused = {}, nil
	-- Nothing to hide unless Sidekick was used; saving should not load it.
	local sidekick = package.loaded["sidekick.cli.terminal"]
	for _, terminal in pairs(sidekick and sidekick.terminals or {}) do
		if terminal:is_open() then
			table.insert(suspended, terminal)
			if terminal:is_focused() then
				focused = terminal
			end
		end
	end
	-- Remember them left to right, so a save does not shuffle the tabs.
	table.sort(suspended, function(a, b)
		local function position(terminal)
			return vim.api.nvim_tabpage_get_number(vim.api.nvim_win_get_tabpage(terminal.win))
		end
		return position(a) < position(b)
	end)
	local tabs = vim.api.nvim_list_tabpages()
	for _, terminal in ipairs(suspended) do
		terminal:hide()
	end
	-- With only agents open, hiding them just now opened a file tab in their place.
	local current = vim.api.nvim_get_current_tabpage()
	stand_in = not vim.tbl_contains(tabs, current) and current or nil
end

function M.resume_after_save()
	local terminals, active, extra_tab = suspended, focused, stand_in
	suspended, focused, stand_in = {}, nil, nil
	if vim.v.exiting ~= vim.NIL then
		return
	end
	-- Backwards, because each tab opens right after the current one.
	for index = #terminals, 1, -1 do
		terminals[index]:open_win()
	end
	-- Restore focus after every terminal has its window back.
	if active then
		active:focus()
	end
	-- Saving should not change which tabs are open.
	if extra_tab and vim.api.nvim_tabpage_is_valid(extra_tab) then
		vim.cmd(vim.api.nvim_tabpage_get_number(extra_tab) .. "tabclose")
	end
end

return M
