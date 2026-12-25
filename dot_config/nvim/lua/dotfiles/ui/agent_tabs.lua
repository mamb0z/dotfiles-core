-- Give each Sidekick agent a tab page of its own, and keep those tabs out of
-- saved sessions.
local M = {}

local suspended = {}
local stand_in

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

--- Open, go to or hide this project's agent. Sidekick's own toggle looks only at the name,
--- so it stopped to ask whenever the same agent was still running for another project.
function M.toggle(name)
	local session = require("sidekick.cli.session")
	for _, terminal in pairs(require("sidekick.cli.terminal").terminals) do
		if terminal.tool.name == name and terminal.cwd == session.cwd() then
			if terminal:is_running() then
				terminal:toggle()
				if terminal:is_open() then
					terminal:focus()
				end
				return
			end
			-- It failed to start and left its message up; clear that away and try again.
			terminal:close()
		end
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

--- A saved session cannot hold a live agent, so an open one would come back as an
--- empty tab. The agent itself keeps running while its tab is closed.
function M.suspend_for_save()
	suspended = {}
	-- Nothing to hide unless Sidekick was used; saving should not load it.
	local sidekick = package.loaded["sidekick.cli.terminal"]
	for _, terminal in pairs(sidekick and sidekick.terminals or {}) do
		if terminal:is_open() then
			table.insert(suspended, { terminal = terminal, focused = terminal:is_focused() })
		end
	end
	local tabs = vim.api.nvim_list_tabpages()
	for _, entry in ipairs(suspended) do
		entry.terminal:hide()
	end
	-- With only agents open, hiding them just now opened a file tab in their place.
	local current = vim.api.nvim_get_current_tabpage()
	stand_in = not vim.tbl_contains(tabs, current) and current or nil
end

function M.resume_after_save()
	local entries, extra_tab = suspended, stand_in
	suspended, stand_in = {}, nil
	if vim.v.exiting ~= vim.NIL then
		return
	end
	for _, entry in ipairs(entries) do
		entry.terminal:open_win()
	end
	-- Focus last, so a manual save leaves the user on the agent they were using.
	for _, entry in ipairs(entries) do
		if entry.focused then
			entry.terminal:focus()
		end
	end
	-- Saving should not change which tabs are open.
	if extra_tab and vim.api.nvim_tabpage_is_valid(extra_tab) then
		vim.cmd(vim.api.nvim_tabpage_get_number(extra_tab) .. "tabclose")
	end
end

-- Agents are reopened by key, where tmux restores the conversation, so a session
-- has nothing to record or rebuild.
function M.capture() end

function M.stage() end

function M.restore(done)
	done()
end

return M
