-- restore project sessions automatically without preserving transient utility buffers.
return {
	"rmagatti/auto-session",
	lazy = false,
	init = function()
		vim.opt.sessionoptions:append("localoptions")
		-- A session can only restart a terminal command, not restore its shell
		-- process or scrollback. Leave terminals out and open a fresh one on
		-- demand with <leader>pt instead of presenting a misleading empty shell.
		vim.opt.sessionoptions:remove("terminal")
		-- Keep the project picker clean without a manual maintenance binding.
		vim.api.nvim_create_autocmd("VimEnter", {
			once = true,
			callback = function()
				require("project-manager.session").prune({ notify = false })
			end,
			desc = "Prune stale project sessions",
		})
	end,

	---enables autocomplete for opts
	opts = {
		-- Neovim sessions cannot serialize transient panel state, so keep it in
		-- AutoSession's companion data file instead of the native layout snapshot.
		save_extra_data = function()
			return require("dotfiles.ui.session_state").capture()
		end,
		restore_extra_data = function(_, extra_data)
			require("dotfiles.ui.session_state").stage(extra_data)
		end,
		-- Codex shows a plain text copy of its chat while you scroll. On exit that would be
		-- closed as a non-file window before its tab could be recorded.
		close_unsupported_windows = { preserve_filetypes = { "sidekick_terminal" } },
		-- Sessions are restored deliberately through <leader>pp or the confirmed
		-- single-file project prompt, never unconditionally on startup.
		-- This was originally set to work around project.nvim silently chdir'ing
		-- on BufEnter/LspAttach (issue #129); that plugin is gone and cwd is now
		-- stable, so flipping this to true is safe if startup restore is wanted.
		auto_restore = false,
		-- An intentionally empty workspace is still a saved project, including after reset.
		auto_delete_empty_sessions = false,
		-- File arguments normally disable AutoSession saving. The project prompt
		-- opts an instance back in only after its cwd has moved to the project.
		args_allow_files_auto_save = function()
			return require("project-manager.state").is_open()
		end,
		pre_save_cmds = {
			function()
				-- Debug and diff tabs hold runtime-only state. ui/session_state.lua owns
				-- the list of what that covers; this only says when to do it.
				require("dotfiles.ui.session_state").suspend_for_save()
			end,
		},
		post_save_cmds = {
			function()
				require("dotfiles.ui.session_state").resume_after_save()
			end,
		},
		pre_cwd_changed_cmds = {
			function()
				require("project-manager.state").set_open(false)
			end,
		},
		post_restore_cmds = {
			function()
				local project_state = require("project-manager.state")
				-- The restored session name is the project root; session.lua owns parsing it.
				project_state.set_open(true, require("project-manager.session").root())
				-- Run after the native tab layout exists so saved tab indexes line up.
				require("dotfiles.ui.session_state").restore()
				-- localoptions replays `setlocal spell` from sessions saved while Vim
				-- spell was on; typos-lsp replaced it, so keep restored windows clean.
				for _, win in ipairs(vim.api.nvim_list_wins()) do
					vim.wo[win][0].spell = false
				end
			end,
		},
		post_delete_cmds = {
			function()
				-- Redraw an open dashboard so a deleted project's row can't be opened,
				-- which would recreate its session. Does nothing without a dashboard.
				vim.schedule(function()
					Snacks.dashboard.update()
				end)
			end,
		},
		no_restore_cmds = {
			function()
				local project_state = require("project-manager.state")
				-- A dashboard picker can restore a project while AutoSession's
				-- delayed startup check is still pending. Its subsequent no-restore
				-- hook must not demote that successfully restored session to
				-- file-only mode.
				local root = require("project-manager.session").root()
				project_state.set_open(root ~= nil, root)
			end,
		},
		-- Use git branch name in session file name
		git_use_branch_name = true,
		-- Suppress session creation/restoration in these directories
		suppressed_dirs = {
			"~/",
			"~/Downloads",
			"~/Desktop",
			"~/Documents",
			"/tmp",
			"/",
		},
		-- Handle cwd changes by updating session
		cwd_change_handling = true,
		-- Don't auto-save when these file types are the only ones open
		bypass_save_filetypes = { "alpha", "dashboard", "lazy" },
	},
}
