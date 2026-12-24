-- Dashboard pieces: the title in block letters with a date line, the cwd's
-- project root, and the file row format.
-- Built in Lua so the dashboard needs no figlet.
local M = {}

-- 3x5 pixel glyphs, drawn two pixel rows per line with half blocks, so each
-- letter costs 4 columns and 3 lines. Small enough that a repo name fits the
-- dashboard pane, where the 6-line NEOVIM banner would not.
local GLYPHS = {
	A = { ".#.", "#.#", "###", "#.#", "#.#" },
	B = { "##.", "#.#", "##.", "#.#", "##." },
	C = { ".##", "#..", "#..", "#..", ".##" },
	D = { "##.", "#.#", "#.#", "#.#", "##." },
	E = { "###", "#..", "##.", "#..", "###" },
	F = { "###", "#..", "##.", "#..", "#.." },
	G = { ".##", "#..", "#.#", "#.#", ".##" },
	H = { "#.#", "#.#", "###", "#.#", "#.#" },
	I = { "###", ".#.", ".#.", ".#.", "###" },
	J = { "..#", "..#", "..#", "#.#", ".#." },
	K = { "#.#", "#.#", "##.", "#.#", "#.#" },
	L = { "#..", "#..", "#..", "#..", "###" },
	M = { "#.#", "###", "###", "#.#", "#.#" },
	N = { "##.", "#.#", "#.#", "#.#", "#.#" },
	O = { ".#.", "#.#", "#.#", "#.#", ".#." },
	P = { "##.", "#.#", "##.", "#..", "#.." },
	Q = { ".#.", "#.#", "#.#", "##.", ".##" },
	R = { "##.", "#.#", "##.", "#.#", "#.#" },
	S = { ".##", "#..", ".#.", "..#", "##." },
	T = { "###", ".#.", ".#.", ".#.", ".#." },
	U = { "#.#", "#.#", "#.#", "#.#", "###" },
	V = { "#.#", "#.#", "#.#", "#.#", ".#." },
	W = { "#.#", "#.#", "###", "###", "#.#" },
	X = { "#.#", "#.#", ".#.", "#.#", "#.#" },
	Y = { "#.#", "#.#", ".#.", ".#.", ".#." },
	Z = { "###", "..#", ".#.", "#..", "###" },
	["0"] = { "###", "#.#", "#.#", "#.#", "###" },
	["1"] = { ".#.", "##.", ".#.", ".#.", "###" },
	["2"] = { "##.", "..#", ".#.", "#..", "###" },
	["3"] = { "##.", "..#", ".#.", "..#", "##." },
	["4"] = { "#.#", "#.#", "###", "..#", "..#" },
	["5"] = { "###", "#..", "##.", "..#", "##." },
	["6"] = { ".##", "#..", "###", "#.#", "###" },
	["7"] = { "###", "..#", ".#.", ".#.", ".#." },
	["8"] = { "###", "#.#", "###", "#.#", "###" },
	["9"] = { "###", "#.#", "###", "..#", "##." },
	["-"] = { "...", "...", "###", "...", "..." },
	["_"] = { "...", "...", "...", "...", "###" },
	["."] = { "...", "...", "...", "...", ".#." },
	[" "] = { "...", "...", "...", "...", "..." },
	["?"] = { "##.", "..#", ".#.", "...", ".#." },
}

local HALF = { ["##"] = "█", ["#."] = "▀", [".#"] = "▄", [".."] = " " }

local function blend(fg, bg, alpha)
	local function channel(shift)
		local a, b = bit.band(bit.rshift(fg, shift), 0xff), bit.band(bit.rshift(bg, shift), 0xff)
		return bit.lshift(math.floor(a * alpha + b * (1 - alpha) + 0.5), shift)
	end
	return channel(16) + channel(8) + channel(0)
end

local function hex_fg(name)
	return vim.api.nvim_get_hl(0, { name = name, link = false }).fg
end

-- Stops are neighbours on the colour wheel (teal -> green -> gold -> orange in
-- gruvbox-like themes): blending two far-apart hues, like teal straight to
-- pink, goes grey in the middle.
local GRADIENT_STOPS = { "Function", "Special", "Type", "Constant" }

-- Base colour of each gradient group, left to right, so the shimmer can
-- brighten a group and put it back. Empty when the theme lacks a stop.
local shimmer_groups = {}

-- One highlight per cell along the stops. Re-set on every render so a
-- theme switch is picked up.
local function gradient(count)
	local stops = {}
	for _, name in ipairs(GRADIENT_STOPS) do
		table.insert(stops, hex_fg(name))
	end
	local groups = {}
	shimmer_groups = {}
	for i = 1, count do
		local group = "DashboardHeaderGradient" .. i
		local hl = { link = "SnacksDashboardHeader" }
		if #stops == #GRADIENT_STOPS then
			local pos = (count > 1 and (i - 1) / (count - 1) or 0) * (#stops - 1)
			local seg = math.min(math.floor(pos), #stops - 2)
			hl = { fg = blend(stops[seg + 2], stops[seg + 1], pos - seg), bold = true }
			table.insert(shimmer_groups, { group = group, fg = hl.fg, shown = hl.fg })
		end
		vim.api.nvim_set_hl(0, group, hl)
		groups[i] = group
	end
	return groups
end

-- Shimmer: a soft bright band sweeps across the title, then rests. Set
-- vim.g.dashboard_header_shimmer = false to keep the title still.
local SHIMMER = {
	fps = 30,
	sweep = 1.2, -- seconds for the band to cross
	pause = 3.5, -- seconds of rest between sweeps
	width = 6, -- band half-width, in cells
	strength = 0.6, -- how far the band's peak blends toward white
}

local shimmer_timer

local function dashboard_visible()
	for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
		if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "snacks_dashboard" then
			return true
		end
	end
	return false
end

local function set_shown(entry, fg)
	if entry.shown ~= fg then
		entry.shown = fg
		vim.api.nvim_set_hl(0, entry.group, { fg = fg, bold = true })
		return true
	end
	return false
end

local function stop_shimmer()
	if shimmer_timer then
		shimmer_timer:stop()
		shimmer_timer:close()
		shimmer_timer = nil
	end
	-- Leave the title at its plain gradient rather than frozen mid-sweep.
	for _, entry in ipairs(shimmer_groups) do
		set_shown(entry, entry.fg)
	end
end

-- Runs only while a dashboard window is on screen; it stops itself once the
-- dashboard is closed or hidden, and the next render starts it again.
local function start_shimmer()
	if shimmer_timer or vim.g.dashboard_header_shimmer == false then
		return
	end
	local started = vim.uv.now()
	shimmer_timer = vim.uv.new_timer()
	shimmer_timer:start(
		0,
		math.floor(1000 / SHIMMER.fps),
		vim.schedule_wrap(function()
			if not shimmer_timer then
				return
			end
			if vim.g.dashboard_header_shimmer == false or #shimmer_groups == 0 or not dashboard_visible() then
				return stop_shimmer()
			end
			local t = ((vim.uv.now() - started) / 1000) % (SHIMMER.sweep + SHIMMER.pause)
			-- The band enters from off the left edge; during the pause it sits
			-- past the right edge, so nothing changes and nothing redraws.
			local center = -SHIMMER.width + (t / SHIMMER.sweep) * (#shimmer_groups + 2 * SHIMMER.width)
			local changed = false
			for i, entry in ipairs(shimmer_groups) do
				local d = math.abs(i - center) / SHIMMER.width
				-- Cosine falloff so the band has soft edges instead of a hard stripe.
				local k = d < 1 and (math.cos(d * math.pi) + 1) / 2 * SHIMMER.strength or 0
				changed = set_shown(entry, k > 0 and blend(0xffffff, entry.fg, k) or entry.fg) or changed
			end
			-- Highlight changes only reach the screen on the next redraw.
			if changed then
				vim.api.nvim__redraw({ flush = true })
			end
		end)
	)
end

--- Block letters as dashboard text chunks, one chunk per glyph column per
--- line so the gradient (and the shimmer band) moves smoothly across cells.
local function banner(text)
	text = text:upper()
	local hls = gradient(#text * 3)
	local chunks = {}
	for line = 1, 3 do
		local index = 0
		for char in text:gmatch(".") do
			index = index + 1
			local glyph = GLYPHS[char] or GLYPHS["?"]
			local top, bottom = glyph[line * 2 - 1], glyph[line * 2] or "..."
			for col = 1, 3 do
				local cell = HALF[top:sub(col, col) .. bottom:sub(col, col)]
				local prefix = (index == 1 and line > 1 and col == 1) and "\n" or ""
				-- The gap after each letter rides on its last column.
				local suffix = col == 3 and " " or ""
				table.insert(chunks, { prefix .. cell .. suffix, hl = hls[(index - 1) * 3 + col] })
			end
		end
	end
	return chunks
end

--- The project the cwd belongs to: the cwd itself when it has a saved
--- session, else the marker or git root of the cwd. nil in places like ~ that
--- are not a project.
local function find_project_root()
	local cwd = vim.uv.cwd()
	local ok, root = pcall(function()
		-- Asks project-manager directly now that dashboard_session.lua is gone;
		-- a marker root with a session was the marker root anyway.
		return require("project-manager.session").find(cwd) and cwd or require("project-manager.root").find(cwd)
	end)
	root = ok and root or Snacks.git.get_root(cwd)
	-- The markers include Makefile etc., so a stray one in ~ must not make home a project.
	if root and vim.fs.normalize(root) == vim.fs.normalize("~") then
		return nil
	end
	return root
end

-- The home view's Open entry asks several times per render; resolve the
-- root (and its git calls) once, then drop it when the tick ends so the next
-- render sees a changed cwd.
local render
function M.cwd_root()
	if not render then
		render = { root = find_project_root() }
		vim.schedule(function()
			render = nil
		end)
	end
	return render.root
end

-- Always the same title: projects open directly, so none is ever shown here.
function M.header()
	local text = banner("nvim")
	-- Each render rebuilt the gradient groups, so (re)start the sweep over them.
	start_shimmer()

	return {
		align = "center",
		padding = 2,
		-- Just the date; the greeting and username were dropped as noise.
		text = vim.list_extend(text, { { "\n\n" .. os.date("%a %d %b · %H:%M"), hl = "SnacksDashboardDesc" } }),
	}
end

--- Snacks' default file format with one change: files under the cwd show
--- relative to it. Absolute paths get squashed to ~/.l/s/c/d/... in the narrow
--- pane; directories (Projects) keep the ~ form so they stay recognizable.
function M.format_file(item, ctx)
	local fname = vim.fn.fnamemodify(item.file, item.icon == "directory" and ":~" or ":~:.")
	fname = ctx.width and #fname > ctx.width and vim.fn.pathshorten(fname) or fname
	if #fname > ctx.width then
		local dir = vim.fn.fnamemodify(fname, ":h")
		local file = vim.fn.fnamemodify(fname, ":t")
		if dir and file then
			file = file:sub(-(ctx.width - #dir - 2))
			fname = dir .. "/…" .. file
		end
	end
	local dir, file = fname:match("^(.*)/(.+)$")
	return dir and { { dir .. "/", hl = "dir" }, { file, hl = "file" } } or { { fname, hl = "file" } }
end

return M
