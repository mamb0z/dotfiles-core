-- load one modular editor configuration for terminal, GUI, and preview modes.
-- Set by nvim-float.py for the read-only Neovide preview window; checked
-- by core.neovide (font size) and plugins/lazy specs (lualine, dashboard).
vim.g.nvim_preview = vim.env.NVIM_PREVIEW == "1"

-- AI completion backend for the blink menu: "copilot" (needs a Copilot
-- subscription), "minuet" (local Ollama), or "off". An environment override
-- lets a launch disable inference without changing the shared config.
local backend = vim.env.NVIM_AI_COMPLETION or vim.g.ai_completion or "minuet"
-- All plugin specs see the same decision, including previews and unrecognized settings.
vim.g.ai_completion = not vim.g.nvim_preview and (backend == "copilot" or backend == "minuet") and backend or nil

-- Keymaps require project-manager.nvim before lazy.setup runs, so clone it into
-- lazy's own plugin directory on first start and put it on the rtp this early.
-- Lazy then manages updates there through plugins/tools/project-manager.lua.
local function install_plugin(repo, flags, label)
	local path = vim.fn.stdpath("data") .. "/lazy/" .. vim.fs.basename(repo)
	if not vim.uv.fs_stat(path) then
		local command = { "git", "clone", "--filter=blob:none" }
		vim.list_extend(command, flags)
		vim.list_extend(command, { "https://github.com/" .. repo, path })
		local output = vim.fn.system(command)
		if vim.v.shell_error ~= 0 then
			-- Remove a partial clone so the next launch can retry.
			vim.fn.delete(path, "rf")
			error("Failed to clone " .. label .. ":\n" .. output)
		end
	end
	vim.opt.rtp:prepend(path)
end

install_plugin("mamb0z/project-manager.nvim", {}, "project-manager.nvim")

require("dotfiles.core.options")
-- Selection-only whitespace glyphs now come from plugins/editor/visual-whitespace.lua.
require("dotfiles.keymaps")
require("dotfiles.core.neovide")
-- Mouse clicks jump the cursor without Neovide/smear-cursor trails.
require("dotfiles.core.mouse_cursor")

-- Nvim 0.12 makes lspconfig skip its legacy commands, so retain only the direct log opener.
vim.api.nvim_create_user_command("LspLog", function() vim.cmd.tabnew(vim.lsp.log.get_filename()) end, {
	desc = "Open the Nvim LSP client log",
})

local theme = require("dotfiles.theme")
local theme_config = theme.prepare()

-- Pin the bootstrap clone to the same lazy.nvim release on every host.
install_plugin("folke/lazy.nvim", { "--branch=v11.17.5", "--single-branch" }, "lazy.nvim v11.17.5")

require("lazy").setup({
	-- One directory per concern. deps holds libraries nothing calls directly;
	-- the rest are named for what the plugin does to the editor, not for how it
	-- is wired -- there is no "extras" bucket to lose things in.
	spec = {
		{ import = "dotfiles.plugins.deps" },
		{ import = "dotfiles.plugins.ui" },
		{ import = "dotfiles.plugins.editor" },
		{ import = "dotfiles.plugins.lsp" },
		{ import = "dotfiles.plugins.git" },
		{ import = "dotfiles.plugins.tools" },
	},
	-- Chezmoi owns this tree; it changes via `chezmoi apply` and a restart,
	-- never by lazy noticing an edit. Drop the reloader and its file watcher.
	change_detection = { enabled = false },
	-- `dotfiles upgrade` points this at the chezmoi source's lockfile, so a
	-- headless `Lazy! sync` records new commits in the checkout instead of the
	-- deployed copy the next apply would overwrite. Unset, lazy's default stands.
	lockfile = vim.env.DOTFILES_LAZY_LOCKFILE,
	-- lazy's UI ignores 'winborder' (default "none"), so match the other floats.
	ui = { border = vim.o.winborder },
	performance = {
		rtp = {
			-- matchit and matchparen stay enabled: nothing here replaces `%` on
			-- pairs or bracket-match highlighting.
			disabled_plugins = {
				"gzip",
				"netrwPlugin",
				"tarPlugin",
				"tohtml",
				"tutor",
				"zipPlugin",
			},
		},
	},
})

require("project-manager").setup()
require("dotfiles.core.autocmds")

-- Startup and live reload share the same application path. The startup
-- snapshot was prepared before plugins loaded so every consumer sees it.
theme.apply(theme_config)
