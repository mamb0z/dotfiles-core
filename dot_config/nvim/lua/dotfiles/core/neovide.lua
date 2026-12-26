-- isolate GUI-only behavior so terminal Neovim remains unaffected.
if not vim.g.neovide then
	return
end

-- Dock launches can miss the shell's config directory, so LazyGit falls back
-- to macOS App Support and skips the shared Delta renderer settings.
if not vim.env.XDG_CONFIG_HOME or vim.env.XDG_CONFIG_HOME == "" then
	vim.env.XDG_CONFIG_HOME = vim.fn.expand("~/.config")
end

-- GUI launches on macOS do not reliably inherit the shell PATH.
local path_sep = ":"

-- A GUI launch may not inherit HOMEBREW_PREFIX either, so fall back to the
-- platform's standard prefix; this was the only user of core/path.lua's helper.
local function homebrew_prefix()
	if vim.env.HOMEBREW_PREFIX and vim.env.HOMEBREW_PREFIX ~= "" then
		return vim.env.HOMEBREW_PREFIX
	end
	local uname = vim.uv.os_uname()
	if uname.sysname ~= "Darwin" then
		return "/home/linuxbrew/.linuxbrew"
	end
	return uname.machine == "arm64" and "/opt/homebrew" or "/usr/local"
end
-- Keep the launcher's PATH verbatim, including duplicates and empty components.
local launcher_path = vim.env.PATH or ""
local present = {}
for _, path in ipairs(vim.split(launcher_path, path_sep, { plain = true })) do
	present[path] = true
end
local paths = launcher_path ~= "" and { launcher_path } or {}
for _, path in ipairs({
	vim.fn.expand("~/.local/bin"),
	vim.fn.expand("~/.local/share/mise/shims"),
	homebrew_prefix() .. "/bin",
}) do
	local stat = not present[path] and vim.uv.fs_stat(path)
	if stat and stat.type == "directory" then
		table.insert(paths, 1, path)
		present[path] = true
	end
end
if #paths > 0 then
	vim.env.PATH = table.concat(paths, path_sep)
end

-- Use the same Maple Mono family as Kitty while preserving each Neovide mode's tuned size.
-- Baking the sizes into guifont keeps <D-0> resetting to these values.
vim.o.guifont = vim.g.nvim_preview and "Maple_Mono_NF:h15.7" or "Maple_Mono_NF:h15"
-- Match Kitty's `modify_font cell_height 120%`: linespace is extra pixels, and
-- ~4px is 20% of Maple Mono's ~19px cell at these sizes.
vim.o.linespace = 4
-- Neovide animates any large viewport jump as a scroll, so a buffer or tab
-- switch slides the new file up into place while the old one is still on
-- screen. Snap instead: this also covers Aerial replacing its Loading buffer
-- asynchronously, which otherwise animates the outline and edgebar redraw.
vim.g.neovide_scroll_animation_length = 0.0
vim.g.neovide_scroll_animation_far_lines = 0
vim.g.neovide_position_animation_length = 0.0
-- Floats like the fff prompt already sit on the picker background; Neovide's
-- drop shadow made them look like separate raised cards.
vim.g.neovide_floating_shadow = false
-- Snacks pickers on the default layout dim the screen with a winblend
-- backdrop float; Neovide blurs behind any blended float, smearing the code.
-- Keep the dim, drop the blur.
vim.g.neovide_floating_blur_amount_x = 0
vim.g.neovide_floating_blur_amount_y = 0

-- GUI-only shortcuts. <D-...> reaches Neovim from nowhere else, so these are
-- defined here rather than in the global key layer.
local map = vim.keymap.set
local function zoom(factor)
	return function()
		local current = vim.g.neovide_scale_factor or 1
		vim.g.neovide_scale_factor = factor == 0 and 1 or math.min(math.max(current * factor, 0.5), 3)
	end
end
map({ "n", "i", "v" }, "<D-s>", function()
	vim.cmd.write()
end, { desc = "Save" })
map("v", "<D-c>", function()
	vim.cmd([[normal! "+y]])
end, { silent = true, desc = "Copy" })
map({ "n", "i", "v", "c", "t" }, "<D-v>", function()
	vim.api.nvim_paste(vim.fn.getreg("+"), true, -1)
end, { silent = true, desc = "Paste" })
local zoom_modes = { "n", "i", "v", "c", "t" }
for _, binding in ipairs({
	{ "<D-=>", 1.1, "Increase" },
	{ "<D-+>", 1.1, "Increase" },
	{ "<D-->", 1 / 1.1, "Decrease" },
	{ "<D-0>", 0, "Reset" },
}) do
	map(zoom_modes, binding[1], zoom(binding[2]), { silent = true, desc = binding[3] .. " font size" })
end
