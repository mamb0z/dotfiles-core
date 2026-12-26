-- Classify dependency and toolchain files that are useful for navigation but
-- should not behave like editable project source.
local M = {}

-- Only these dependency directories are shared by display and read-only policy.
M.common_directories = { "node_modules", "site-packages", "vendor" }
M.autocmd_patterns = vim.tbl_map(function(name)
	return "*/" .. name .. "/*"
end, M.common_directories)
vim.list_extend(M.autocmd_patterns, {
	"*/homebrew/Cellar/*",
	"*/mise/installs/*",
	"*/nvim/mason/*",
	"*/nvim/lazy/*",
	vim.fn.expand("~") .. "/go/*",
	vim.fn.expand("~") .. "/.rustup/toolchains/*/lib/*",
	-- Crate sources reached via go-to-definition are shared Cargo cache, not project code.
	vim.fn.expand("~") .. "/.cargo/registry/*",
	vim.fn.expand("~") .. "/.cargo/git/checkouts/*",
})

local path_patterns = vim.tbl_map(vim.fn.glob2regpat, M.autocmd_patterns)

function M.contains(path)
	if type(path) ~= "string" or path == "" then
		return false
	end

	path = vim.fs.normalize(path)
	for _, pattern in ipairs(path_patterns) do
		if vim.fn.match(path, pattern) >= 0 then
			return true
		end
	end

	return false
end

return M
