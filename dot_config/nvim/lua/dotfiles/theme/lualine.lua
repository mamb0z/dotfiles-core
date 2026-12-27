-- Build lualine colors from the resolved theme snapshot.
local M = {}

function M.build(theme)
	local p = theme.palette
	local function section(fg, bg) return { fg = fg, bg = bg or theme.section_bg } end
	-- Lualine otherwise mirrors the mode badge onto the right-hand position block.
	local function mode(a, b, c)
		return { a = a, b = b, c = c, x = section(p.fg), y = section(theme.muted), z = section(theme.muted) }
	end

	local result = { inactive = mode(section(theme.comment), section(theme.comment), section(theme.comment, p.bg)) }
	-- The palette lists the modes, so each accent becomes one lualine mode.
	for name, accent in pairs(theme.accents) do
		-- Only the mode badge carries a saturated background.
		local badge = { fg = theme.accent_foregrounds[name], bg = accent, gui = "bold" }
		result[name] = mode(badge, section(p.fg), section(p.fg))
	end
	return result
end

return M
