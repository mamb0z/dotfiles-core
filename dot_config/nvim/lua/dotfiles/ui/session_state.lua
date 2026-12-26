-- Keep auto-session's single custom-data slot extensible for independent layout owners.
local M = {}

local owners = {
	{ name = "dap", module = "dotfiles.ui.dap.session" },
	{ name = "explorer", module = "dotfiles.ui.explorer.session" },
	-- Rebuild diff tabs after ordinary tabs and their sidebars have been restored.
	{ name = "codediff", module = "dotfiles.ui.codediff.session" },
	-- Agent tabs go last: they are left out of the tab positions the others save.
	{ name = "agents", module = "dotfiles.ui.agent_tabs" },
}

local pending

function M.capture()
	local state = {}
	for _, owner in ipairs(owners) do
		state[owner.name] = require(owner.module).capture()
	end
	return vim.json.encode(state)
end

function M.stage(extra_data)
	local ok, state = pcall(vim.json.decode, extra_data)
	-- Keep one payload until restore starts. Missing or invalid data resets each owner.
	pending = ok and type(state) == "table" and state or nil
end

local function live_hooks(method)
	require("dotfiles.ui.dap")[method]()
	-- Agents stay live in tmux. Hide their tabs for a save only if they have been used.
	local agents = package.loaded["dotfiles.ui.agent_tabs"]
	if agents then
		agents[method]()
	end
	require("dotfiles.ui.codediff.session")[method]()
end

function M.suspend_for_save()
	live_hooks("suspend_for_save")
end

function M.resume_after_save()
	live_hooks("resume_after_save")
end

function M.restore()
	local state = pending or {}
	pending = nil
	local function restore_owner(index)
		local owner = owners[index]
		if not owner then
			return
		end

		-- Wait for asynchronous owners before another one is allowed to change the active tab.
		local slice = state[owner.name]
		require(owner.module).restore(type(slice) == "table" and slice or {}, function()
			restore_owner(index + 1)
		end)
	end

	restore_owner(1)
end

return M
