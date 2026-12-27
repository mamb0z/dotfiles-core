-- The dashboard: one home view that looks the same in every directory. Picking
-- a project opens it straight away; there is no per-project screen in between.
local M = {}

local header = require("dotfiles.ui.dashboard_header")

-- Saved projects come from project-manager.nvim, which groups sessions by root
-- (this used to be ui/dashboard_session.lua). One render reads them several
-- times -- key checks and the project list -- so share the list until the
-- render's tick ends. A broken session store only hides entries.
local projects_cache
local function projects()
	if not projects_cache then
		local ok, list = pcall(require("project-manager.session").projects)
		projects_cache = ok and list or {}
		vim.schedule(function() projects_cache = nil end)
	end
	return projects_cache
end

-- Kept from the original module: core/autocmds.lua opens the dashboard here.
function M.show()
	if not (Snacks and Snacks.dashboard) then return end

	-- Snacks hides the tabline for the dashboard; nothing restores it once a
	-- real buffer takes over, so remember the value and put it back.
	local saved_tabline = vim.o.showtabline
	Snacks.dashboard()
	-- Cleared group, not just `once`: show() may run again before any BufEnter,
	-- and a second pending handler would restore a stale showtabline.
	vim.api.nvim_create_autocmd("BufEnter", {
		group = vim.api.nvim_create_augroup("dashboard_tabline_restore", { clear = true }),
		once = true,
		desc = "Restore showtabline once a real buffer replaces the dashboard",
		callback = function()
			if vim.bo.filetype ~= "snacks_dashboard" then vim.o.showtabline = saved_tabline end
		end,
	})
end

-- Terminal sections share the dashboard filetype but never own its action keys.
local function each_action(callback)
	for _, buf in ipairs(vim.api.nvim_list_bufs()) do
		if vim.bo[buf].filetype == "snacks_dashboard" and vim.bo[buf].buftype ~= "terminal" then
			for _, map in ipairs(vim.api.nvim_buf_get_keymap(buf, "n")) do
				if map.desc == "Dashboard action" then callback(buf, map) end
			end
		end
	end
end

local group = vim.api.nvim_create_augroup("dotfiles_dashboard_keys", { clear = true })
-- Snacks never unmaps the previous render's keys, so without this a row that
-- disappears (such as `s` after :cd) would keep its key working.
vim.api.nvim_create_autocmd("User", {
	group = group,
	pattern = "SnacksDashboardUpdatePre",
	callback = function()
		each_action(function(buf, map) pcall(vim.keymap.del, "n", map.lhs, { buffer = buf }) end)
	end,
})
vim.api.nvim_create_autocmd("User", {
	group = group,
	pattern = "SnacksDashboardUpdatePost",
	callback = function()
		-- Snacks maps autokeys (1-9, 0, a...) without nowait, and comfy-line-numbers'
		-- global 1j/11k/... maps make `1` wait out timeoutlen before opening a file.
		-- Autokeys are single characters at this list size, so nowait is safe.
		each_action(function(buf, map)
			if map.nowait == 0 and map.callback then
				vim.keymap.set("n", map.lhs, map.callback, { buffer = buf, nowait = true, desc = map.desc })
			end
		end)
	end,
})

-- Restores the current branch's session, or starts a fresh one without it.
local function open_root(root) require("project-manager.launch").open_root(root) end

local function pick_project()
	local items = {}
	for _, project in ipairs(projects()) do
		-- Search and render the same label while launching with the absolute root.
		local display = vim.fn.fnamemodify(project.root, ":~")
		table.insert(items, {
			text = project.name .. " " .. display,
			display = display,
			name = project.name,
			root = project.root,
		})
	end
	Snacks.picker.pick({
		title = "Projects",
		items = items,
		layout = { preset = "select" },
		format = function(item) return { { item.name .. "  " }, { item.display, "Comment" } } end,
		-- Scheduled so the picker is fully closed before the session replaces the layout.
		confirm = function(picker, item)
			picker:close()
			if item then vim.schedule(function() open_root(item.root) end) end
		end,
	})
end

local function home_keys()
	local keys = { gap = 1, padding = 1 }
	-- cwd_root() already prefers a cwd with its own saved session over the
	-- marker root, so `nvim` from a subdirectory still finds its project.
	local cwd_root = header.cwd_root()
	-- `s` goes straight into the cwd's project, with no second key to confirm.
	if cwd_root then
		local function open() open_root(cwd_root) end
		table.insert(keys, { icon = " ", key = "s", desc = "Open " .. vim.fs.basename(cwd_root), action = open })
	end
	-- Load these modules only when their row is chosen.
	local function open_directory() require("project-manager.picker").open_directory() end
	local function recent_files() Snacks.picker.recent() end
	return vim.list_extend(keys, {
		{ icon = " ", key = "p", desc = "Find Project", action = pick_project },
		{ icon = " ", key = "o", desc = "Open Directory", action = open_directory },
		{ icon = " ", key = "n", desc = "New File", action = ":ene | startinsert" },
		{ icon = " ", key = "r", desc = "Recent Files", action = recent_files },
		{ icon = " ", key = "q", desc = "Quit", action = ":qa" },
	})
end

local function project_list(limit)
	local items = {}
	for _, project in ipairs(projects()) do
		table.insert(
			items,
			{ file = project.root, icon = "directory", autokey = true, action = function() open_root(project.root) end }
		)
		if #items >= limit then break end
	end
	return items
end

--- The dashboard's sections, rebuilt on every render.
function M.sections()
	return {
		header.header(),
		home_keys(),
		{ pane = 2, icon = " ", title = "Projects", indent = 2, padding = 1, project_list(6) },
		-- Not scoped to the cwd: home is meant to look the same everywhere.
		{ pane = 2, icon = " ", title = "Recent Files", section = "recent_files", indent = 2, padding = 1 },
	}
end

return M
