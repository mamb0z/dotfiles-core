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

local ansi_keys = {
	"bg",
	"fg",
	"black",
	"red",
	"green",
	"yellow",
	"blue",
	"magenta",
	"cyan",
	"white",
	"bright_black",
	"bright_red",
	"bright_green",
	"bright_yellow",
	"bright_blue",
	"bright_magenta",
	"bright_cyan",
	"bright_white",
}

local fallbacks = {
	bg = "ui_bg",
	fg = "ui_fg",
	black = "bg",
	red = "bright_red",
	green = "bright_green",
	yellow = "bright_yellow",
	blue = "bright_blue",
	magenta = "bright_magenta",
	cyan = "bright_cyan",
	white = "fg",
	bright_black = "black",
	bright_red = "red",
	bright_green = "green",
	bright_yellow = "yellow",
	bright_blue = "blue",
	bright_magenta = "magenta",
	bright_cyan = "cyan",
	bright_white = "white",
}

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

function M.contrast(left, right)
	local left_luminance = relative_luminance(left)
	local right_luminance = relative_luminance(right)
	local lighter = math.max(left_luminance, right_luminance)
	local darker = math.min(left_luminance, right_luminance)
	return (lighter + 0.05) / (darker + 0.05)
end

-- Preserve the palette hue where possible, but lift dark colors (or darken
-- light ones) until small editor text remains readable on its surface.
function M.ensure_contrast(color, background, minimum)
	if M.contrast(color, background) >= minimum then
		return color
	end
	local target = M.contrast("#ffffff", background) > M.contrast("#000000", background) and "#ffffff" or "#000000"
	for step = 1, 100 do
		local candidate = M.blend(target, color, step / 100)
		if M.contrast(candidate, background) >= minimum then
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

	for _, name in ipairs(ansi_keys) do
		colors[name] = M.pick(raw, name, fallbacks[name])
	end

	-- UI aliases may be the only foreground/background supplied by an older
	-- generated theme, so honor them before falling back to the complete base.
	colors.bg = raw.bg or raw.ui_bg or M.defaults.bg
	colors.fg = raw.fg or raw.ui_fg or M.defaults.fg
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
		guide = roles.guide or M.blend(colors.fg, colors.bg, 0.22),
		-- Borders are structural rather than prose, so the 3:1 UI-component floor applies.
		border = roles.border or M.ensure_contrast(M.blend(colors.fg, colors.bg, 0.35), colors.bg, 3),
		cursorline = roles.cursorline or M.blend(colors.fg, colors.bg, 0.055),
		surface = roles.surface or M.blend(colors.fg, colors.bg, 0.09),
		surface_high = roles.surface_high or M.blend(colors.fg, colors.bg, 0.16),
		selection = roles.selection or M.blend(accents.normal, colors.bg, 0.30),
		inactive = roles.guide or M.blend(colors.fg, colors.bg, 0.22),
		section_bg = roles.surface or M.blend(colors.fg, colors.bg, 0.07),
		section_alt = roles.surface or M.blend(colors.fg, colors.bg, 0.07),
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
