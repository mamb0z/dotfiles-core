-- Normalize terminal palettes and derive shared theme color roles.
local M = {}

M.defaults = {
	bg = "#1e1e2e",
	fg = "#cdd6f4",
	black = "#45475a",
	red = "#f38ba8",
	green = "#a6e3a1",
	yellow = "#f9e2af",
	blue = "#89b4fa",
	magenta = "#cba6f7",
	cyan = "#94e2d5",
	white = "#bac2de",
	bright_black = "#585b70",
	bright_red = "#f38ba8",
	bright_green = "#a6e3a1",
	bright_yellow = "#f9e2af",
	bright_blue = "#89b4fa",
	bright_magenta = "#cba6f7",
	bright_cyan = "#94e2d5",
	bright_white = "#a6adc8",
}

-- The terminal numbers the eight base colors first and their bright partners second.
local base = { "black", "red", "green", "yellow", "blue", "magenta", "cyan", "white" }
M.terminal_keys = vim.list_extend({}, base)
local fallbacks = { bg = "ui_bg", fg = "ui_fg", black = "bg", white = "fg" }
for _, name in ipairs(base) do
	local bright = "bright_" .. name
	table.insert(M.terminal_keys, bright)
	fallbacks[name] = fallbacks[name] or bright
	fallbacks[bright] = name
end

function M.pick(palette, name, fallback)
	return palette[name] or palette[fallback] or M.defaults[name] or M.defaults[fallback]
end

function M.rgb(hex)
	return tonumber(hex:sub(2, 3), 16), tonumber(hex:sub(4, 5), 16), tonumber(hex:sub(6, 7), 16)
end

function M.blend(foreground, background, amount)
	local fr, fg, fb = M.rgb(foreground)
	local br, bg, bb = M.rgb(background)
	local function channel(front, back)
		return math.floor(front * amount + back * (1 - amount) + 0.5)
	end
	return string.format("#%02x%02x%02x", channel(fr, br), channel(fg, bg), channel(fb, bb))
end

local function relative_luminance(hex)
	local red, green, blue = M.rgb(hex)
	local function linear(channel)
		channel = channel / 255
		return channel <= 0.04045 and channel / 12.92 or ((channel + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
end

local function contrast_ratio(left_luminance, right_luminance)
	local lighter = math.max(left_luminance, right_luminance)
	local darker = math.min(left_luminance, right_luminance)
	return (lighter + 0.05) / (darker + 0.05)
end

function M.contrast(left, right)
	return contrast_ratio(relative_luminance(left), relative_luminance(right))
end

-- Preserve the palette hue where possible, but lift dark colors (or darken
-- light ones) until small editor text remains readable on its surface.
function M.ensure_contrast(color, background, minimum)
	-- The background is fixed throughout the shade search.
	local bg = relative_luminance(background)
	if contrast_ratio(relative_luminance(color), bg) >= minimum then
		return color
	end
	local target = contrast_ratio(1, bg) > contrast_ratio(0, bg) and "#ffffff" or "#000000"
	for step = 1, 100 do
		local candidate = M.blend(target, color, step / 100)
		if contrast_ratio(relative_luminance(candidate), bg) >= minimum then
			return candidate
		end
	end
	return target
end

local function resolve_mode(requested, bg)
	if requested == "dark" or requested == "light" then
		return requested
	end

	local red, green, blue = M.rgb(bg)
	local brightness = (0.2126 * red + 0.7152 * green + 0.0722 * blue) / 255
	return brightness > 0.55 and "light" or "dark"
end

local function best_foreground(bg, fg, accent)
	-- Badges need readable text even when both terminal neutrals are mid-tones.
	local color = M.contrast(bg, accent) >= M.contrast(fg, accent) and bg or fg
	return M.ensure_contrast(color, accent, 4.5)
end

-- Turn a possibly incomplete Gogh palette into the one snapshot every theme
-- consumer uses. Metadata is copied through so callers can publish it without
-- retaining a second, partially resolved representation.
function M.resolve(theme)
	theme = theme or {}
	local raw = theme.palette or {}
	-- Shared roles take precedence. Keep standalone startup and legacy imports usable.
	local roles = theme.roles or {}
	local colors = {}

	-- Legacy UI aliases participate in the same lookup as the terminal slots.
	for name in pairs(M.defaults) do
		colors[name] = M.pick(raw, name, fallbacks[name])
	end

	-- Guard Normal text at the shared palette boundary so every editor surface
	-- starts with readable foreground/background contrast.
	colors.fg = roles.terminal_fg or M.ensure_contrast(colors.fg, colors.bg, 4.5)

	local mode = resolve_mode(theme.background or theme.mode, colors.bg)
	local syntax = {}
	for _, name in ipairs({ "red", "green", "yellow", "blue", "magenta", "cyan" }) do
		-- Normal ANSI colors softened toward text avoid fluorescent code; bright slots stay terminal-only.
		syntax[name] = roles["syntax_" .. name]
			or M.ensure_contrast(M.blend(colors[name], colors.fg, 0.75), colors.bg, 4.5)
	end

	local accents = {
		normal = roles.blue or M.ensure_contrast(raw.ui_accent or raw.ui_active or syntax.blue, colors.bg, 4.5),
		insert = syntax.green,
		visual = syntax.magenta,
		replace = syntax.red,
		command = syntax.yellow,
		terminal = syntax.cyan,
	}

	-- Inactive windows share the guide shade and statusline sections share their own surface.
	local guide = roles.guide or M.blend(colors.fg, colors.bg, 0.22)
	local section = roles.surface or M.blend(colors.fg, colors.bg, 0.07)
	local resolved = {
		name = theme.name,
		colorscheme = theme.colorscheme or "dotfiles-gogh",
		lualine = theme.lualine or "dotfiles-gogh",
		mode = mode,
		background = mode,
		-- Contrast-adjusted colors; nothing needs the palette as written in the file.
		palette = colors,
		syntax = syntax,
		accents = accents,
		-- Terminal gray slots can equal normal text; derive editor hierarchy instead.
		comment = roles.prompt_muted or M.ensure_contrast(M.blend(colors.fg, colors.bg, 0.55), colors.bg, 4.5),
		muted = roles.prompt_muted or M.ensure_contrast(M.blend(colors.fg, colors.bg, 0.65), colors.bg, 4.5),
		guide = guide,
		-- Borders are structural rather than prose, so the 3:1 UI-component floor applies.
		border = roles.border or M.ensure_contrast(M.blend(colors.fg, colors.bg, 0.35), colors.bg, 3),
		cursorline = roles.cursorline or M.blend(colors.fg, colors.bg, 0.055),
		surface = roles.surface or M.blend(colors.fg, colors.bg, 0.09),
		surface_high = roles.surface_high or M.blend(colors.fg, colors.bg, 0.16),
		selection = roles.selection or M.blend(accents.normal, colors.bg, 0.30),
		inactive = guide,
		section_bg = section,
		section_alt = section,
	}

	-- Selected rows have their own foreground so light and dark palettes both work.
	resolved.selection_fg = roles.selection_fg or M.ensure_contrast(colors.fg, resolved.selection, 4.5)
	resolved.accent_foregrounds = {}
	-- Mode badges pair each shared accent with its own readable label.
	local labels = {
		normal = roles.on_blue,
		insert = roles.on_syntax_green,
		visual = roles.on_syntax_magenta,
		replace = roles.on_syntax_red,
		command = roles.on_syntax_yellow,
		terminal = roles.on_syntax_cyan,
	}
	for name, accent in pairs(accents) do
		resolved.accent_foregrounds[name] = labels[name] or best_foreground(colors.bg, colors.fg, accent)
	end

	return resolved
end

return M
