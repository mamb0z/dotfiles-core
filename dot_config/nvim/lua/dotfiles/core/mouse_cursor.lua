-- skip Neovide's cursor animation for mouse clicks: the eye is already where the
-- cursor lands, so a trail only draws attention away from it.
-- Keyboard motion keeps its animation. smear-cursor handles this itself now via
-- its smear_on_mouse option (plugins/editor/smear.lua), so only Neovide is left here.

local mouse_keys = {}
for _, button in ipairs({ "Left", "Middle", "Right" }) do
	for _, event in ipairs({ "Mouse", "Release" }) do
		-- Multi-clicks arrive as distinct keys (<2-LeftMouse> ...), not repeats.
		for _, prefix in ipairs({ "", "2-", "3-", "4-" }) do
			mouse_keys[vim.keycode("<" .. prefix .. button .. event .. ">")] = true
		end
	end
end

-- Long enough to cover a click's release and the explorer opening a file on it;
-- each further mouse event pushes the restore out again.
local RESTORE_DELAY_MS = 150
-- Neovide's documented default, used when the config never set its own length.
local NEOVIDE_DEFAULT_LENGTH = 0.15

local suppressed = false
local saved_neovide_length
local generation = 0

local function suppress()
	if suppressed then
		return
	end
	suppressed = true
	if vim.g.neovide then
		saved_neovide_length = vim.g.neovide_cursor_animation_length or NEOVIDE_DEFAULT_LENGTH
		vim.g.neovide_cursor_animation_length = 0
	end
end

local function restore()
	suppressed = false
	if vim.g.neovide and saved_neovide_length then
		vim.g.neovide_cursor_animation_length = saved_neovide_length
	end
end

-- Only Neovide needs this hook now; terminal smear-cursor handles mouse moves itself.
if not vim.g.neovide then
	return
end

vim.on_key(function(key)
	if not mouse_keys[key] then
		return
	end
	suppress()
	generation = generation + 1
	local mine = generation
	vim.defer_fn(function()
		-- A later mouse event owns the restore now.
		if generation == mine then
			restore()
		end
	end, RESTORE_DELAY_MS)
end, vim.api.nvim_create_namespace("mouse_cursor_no_animation"))
