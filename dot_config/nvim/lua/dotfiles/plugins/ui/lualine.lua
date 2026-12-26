-- expose useful editor and Java context while following the active palette.
return {
	{
		"nvim-lualine/lualine.nvim",
		config = function()
			local jdt = require("dotfiles.lsp.java.classfile")
			local project_state = require("project-manager.state")
			local project_root = require("project-manager.root")
			-- project-manager.nvim's path helpers replace the duplicate core/path.lua.
			local path_util = require("project-manager.util.path")
			local theme_state = require("dotfiles.theme")
			local lib_patterns = {
				"/%.venv/",
				"/%.cargo/registry/",
				"/go/pkg/mod/",
				"/%.m2/repository/",
				"/%.gradle/caches/",
			}
			-- Display-only caches above must never enter the read-only autocmd patterns.
			for _, name in ipairs(require("dotfiles.lsp.library_paths").common_directories) do
				table.insert(lib_patterns, "/" .. vim.pesc(name) .. "/")
			end

			local function is_lib_path(path)
				for _, pattern in ipairs(lib_patterns) do
					if path:match(pattern) then
						return true
					end
				end
				return false
			end

			local function is_agent()
				return vim.bo.filetype == "sidekick_terminal"
			end

			local function not_agent()
				return not is_agent()
			end

			local function smart_path()
				-- A chat has no file, so say which agent it is and the project it works in.
				if is_agent() then
					return require("dotfiles.ui.agent_tabs").describe(vim.api.nvim_get_current_win()) or ""
				end

				local path = vim.fn.expand("%:p")
				-- Terminal names are "term://folder//pid:command"; only the command is worth reading.
				if vim.bo.buftype == "terminal" then
					local command = path:match("^term://.-//%d+:(%S+)")
					return command and vim.fs.basename(command) or "terminal"
				end
				if path == "" then
					return ""
				end

				-- Show readable filenames instead of CodeDiff's encoded revision-buffer URIs.
				if vim.startswith(path, "codediff://") then
					return vim.fn.expand("%:t")
				end

				if jdt.is_jdt(path) then
					local fqcn = jdt.fqcn(path)
					return jdt.JAVA_ICON .. " " .. (fqcn or path) .. " (decompiled)"
				end

				local normalized = path_util.normalize(path)
				local root = project_state.is_open() and project_root.current() or project_root.buffer(0)

				if vim.bo.buftype == "" and root and path_util.under(normalized, root) then
					return vim.fs.relpath(root, normalized)
				end

				-- Wide windows show the home-relative path, narrow ones show the filename.
				local label = vim.fn.fnamemodify(path, vim.fn.winwidth(0) < 80 and ":t" or ":~")

				-- A real file outside the project root and outside any known
				-- dependency cache wandered in from somewhere else entirely.
				if vim.bo.buftype == "" and not is_lib_path(normalized) then
					return "↗ " .. label
				end

				return label
			end

			-- The builtin `location` component stops at the cursor; append the
			-- buffer's line count so the position reads as "line X of Y" rather
			-- than a number with nothing to measure against.
			local function location()
				return string.format("%d:%d/%d", vim.fn.line("."), vim.fn.col("."), vim.api.nvim_buf_line_count(0))
			end

			local function apply()
				local resolved = theme_state.current()
				local lualine_theme = resolved.lualine
				if lualine_theme == "dotfiles-gogh" then
					lualine_theme = require("dotfiles.theme.lualine").build(resolved)
				end

				-- Dropbar owns the winbar. Keep tabs and workspace status on the bottom row.
				vim.o.showtabline = 0
				vim.o.tabline = ""
				require("lualine").setup({
					sections = {
						lualine_a = {
							{
								"mode",
								-- No Hydra badge any more: the which-key modes show their own popup.
								fmt = function(str)
									return str:sub(1, 1)
								end,
							},
						},
						lualine_b = vim.g.nvim_preview and {} or {
							{
								"tabs",
								mode = 2,
								path = 0,
								-- Agent tabs show the chat's own title, which changes as you talk. Read on
								-- every redraw, so it stays current without tracking title changes.
								fmt = function(name, tab)
									local title = require("dotfiles.ui.agent_tabs").title(tab.tabId)
									-- A bare % in a title would be read as a statusline code.
									return title and title:gsub("%%", "%%%%") or name
								end,
								max_length = function()
									return math.floor(vim.o.columns * 0.45)
								end,
								tabs_color = {
									active = { fg = resolved.accents.normal, bg = resolved.selection },
									inactive = { fg = resolved.muted, bg = resolved.section_bg },
								},
								symbols = { modified = " ●" },
							},
						},
						lualine_c = { "branch", "diff" },
						lualine_x = { "diagnostics" },
						lualine_y = {
							-- Keep the read-only lock beside the path after moving breadcrumbs to Dropbar.
							{
								smart_path,
								fmt = function(path)
									return vim.bo.readonly and path .. " " or path
								end,
							},
							{ "filetype", colored = false, cond = not_agent },
						},
						-- Cursor position means nothing in a chat that scrolls itself.
						lualine_z = { { location, cond = not_agent } },
					},
					options = {
						theme = lualine_theme,
						globalstatus = true,
						section_separators = "",
						component_separators = "",
					},
				})
				-- Disabling lualine's tabline restores its saved option, so hide it after setup.
				vim.o.showtabline = 0
			end

			-- Older sessions may restore the former top tabline and per-window statuslines.
			vim.api.nvim_create_autocmd("SessionLoadPost", {
				group = vim.api.nvim_create_augroup("DotfilesStatusLayout", { clear = true }),
				callback = function()
					vim.o.showtabline = 0
					vim.o.laststatus = 3
				end,
			})

			apply()

			-- A live reload publishes a new snapshot before notifying consumers.
			vim.api.nvim_create_autocmd("User", {
				pattern = "DotfilesThemeChanged",
				callback = apply,
			})
		end,
	},
}
