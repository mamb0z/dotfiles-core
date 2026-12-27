-- read the shell's persisted theme so Neovim and terminal tools switch together.
local M = {}
local palette = require("dotfiles.theme.palette")
local current

local nvim_fields = { nvim_colorscheme = "colorscheme", nvim_lualine = "lualine", nvim_background = "background" }

local function state_file()
	return vim.fs.joinpath(vim.fn.expand(vim.env.XDG_STATE_HOME or "~/.local/state"), "dotfiles", "theme")
end

-- A missing, empty or blank preference all mean that no theme was chosen.
local function read_theme_name()
	local file = io.open(state_file(), "r")
	if not file then return nil end
	local line = vim.trim(file:read("*l") or "")
	file:close()
	return line ~= "" and line or nil
end

-- Gogh is the only palette source, so there is a single folder to look in.
local function parse_theme(theme_name)
	local data_home = vim.fn.expand(vim.env.XDG_DATA_HOME or "~/.local/share")
	local file = io.open(vim.fs.joinpath(data_home, "dotfiles", "gogh", "themes", theme_name .. ".sh"), "r")
	if not file then return nil end

	local theme = { name = theme_name, palette = {} }
	for line in file:lines() do
		line = vim.trim(line)
		theme.mode = theme.mode or line:match("^# Mode:%s*(%S+)$")
		local name, value = line:match("^([%a_][%w_]*)%s*=%s*['\"](.+)['\"]$")
		local field = nvim_fields[name]
		if field then
			theme[field] = theme[field] or value
		elseif name and value:match("^#%x%x%x%x%x%x$") then
			-- The resolver looks colors up by name, so keys it does not know are harmless.
			theme.palette[name] = value:lower()
		end
	end
	file:close()
	return theme
end

-- The resolved snapshot also exists in system mode and after a live reset.
-- Read colors as data so a GUI launch needs neither Zsh nor a populated cache.
local function read_active()
	local file = io.open(state_file() .. "-active", "r")
	if not file then return nil end
	local name = file:read("*l")
	file:read("*l") -- Previous selection is only used by the shell.
	local mode = file:read("*l")
	local raw, roles = {}, {}
	for line in file:lines() do
		local key, value = line:match("^([%w_]+)=(#%x%x%x%x%x%x)$")
		if key then
			local role = key:match("^theme_ui_(.+)$")
			local target = role and roles or raw
			target[role or key] = value:lower()
		end
	end
	file:close()
	if name and raw.bg and raw.fg and roles.terminal_fg and (mode == "dark" or mode == "light") then
		return { name = name, mode = mode, palette = raw, roles = roles }
	end
end

function M.resolve()
	local active = read_active()
	if active then return palette.resolve(active) end

	-- Older installations may have only a persisted Gogh import.
	local theme_name = read_theme_name()
	local parsed = theme_name and parse_theme(theme_name) or nil

	if parsed then
		-- The resolver supplies renderer defaults for both file and environment selections.
		parsed.mode = parsed.mode or vim.env._DOTFILES_THEME_MODE
		return palette.resolve(parsed)
	end

	return palette.resolve({
		name = vim.env._DOTFILES_THEME_NAME,
		mode = vim.env._DOTFILES_THEME_MODE,
		colorscheme = vim.env._DOTFILES_NVIM_COLORSCHEME,
		lualine = vim.env._DOTFILES_NVIM_LUALINE,
		background = vim.env._DOTFILES_NVIM_BACKGROUND,
	})
end

function M.current()
	if not current then current = M.resolve() end
	return current
end

-- Lua code reads current(); these variables are for programs started from Neovim.
local function publish(theme)
	vim.env._DOTFILES_THEME_NAME = theme.name
	vim.env._DOTFILES_THEME_MODE = theme.mode
	vim.env._DOTFILES_NVIM_COLORSCHEME = theme.colorscheme
	vim.env._DOTFILES_NVIM_LUALINE = theme.lualine
	vim.env._DOTFILES_NVIM_BACKGROUND = theme.background
	current = theme

	return theme
end

-- Resolve once before plugins load so early consumers (notably lualine) see
-- the same snapshot that the colorscheme application will use.
function M.prepare() return publish(M.resolve()) end

function M.apply(theme)
	theme = publish(theme or M.resolve())
	vim.o.background = theme.mode
	vim.cmd.colorscheme(theme.colorscheme)
	vim.api.nvim_exec_autocmds("User", { pattern = "DotfilesThemeChanged", data = { theme = theme } })

	return theme
end

-- Re-read the persisted state and reapply it to a session that's already
-- running (e.g. a Noctalia theme change broadcast via `nvim --server`).
function M.reapply() return M.apply(M.resolve()) end

vim.api.nvim_create_user_command("DotfilesThemeReload", M.reapply, {
	desc = "Reapply the persisted dotfiles theme (colorscheme + lualine)",
})

return M
