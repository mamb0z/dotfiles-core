-- Copy useful context without disturbing the clipboard when it is unavailable.
local M = {}
-- project-manager.nvim ships the same shell and path helpers, so reuse them
-- rather than keeping a second copy in this config.
local cli = require("project-manager.util.cli")
local project_root = require("project-manager.root")
local path_util = require("project-manager.util.path")

local function file_path()
	local name = vim.api.nvim_buf_get_name(0)
	if vim.bo.buftype ~= "" or name == "" or name:match("^%w+://") then return nil end
	return path_util.normalize(name)
end

function M.value(kind)
	if kind == "project" then return project_root.current(), "No project root available" end

	local file = file_path()
	if kind == "branch" or kind == "commit" then
		local root = file and vim.fs.dirname(file) or project_root.current()
		if not root then return nil, "No Git repository available" end
		-- A missing branch on detached HEAD must leave the clipboard alone.
		local command = kind == "branch" and { "git", "-C", root, "symbolic-ref", "--quiet", "--short", "HEAD" }
			or { "git", "-C", root, "rev-parse", "--verify", "HEAD" }
		return cli.capture(command),
			kind == "branch" and "No Git branch available (outside a repository or detached HEAD)"
				or "No Git HEAD commit available"
	end

	if not file then return nil, "No named file in this buffer" end
	if kind == "absolute" then
		return file
	elseif kind == "filename" then
		return vim.fs.basename(file)
	elseif kind == "relative" then
		local root = project_root.current()
		if not root or not path_util.under(file, root) then
			return nil, "Current file is outside the project or no project root is available"
		end
		return vim.fs.relpath(root, file)
	end
	return nil, "Unknown yank target"
end

function M.copy(kind)
	local value, err = M.value(kind)
	-- Leave the clipboard alone when there is nothing to copy.
	if not value then return vim.notify(err, vim.log.levels.WARN) end
	vim.fn.setreg("+", value, "v")
	vim.fn.setreg('"', value, "v")
	vim.notify("Copied: " .. value)
end

return M
