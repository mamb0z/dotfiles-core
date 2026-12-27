-- Recover Java navigation where jdtls cannot resolve import definitions directly.
-- This stays separate from classfile URI formatting because it owns buffer mappings.
-- Smart gd/gr for Java: falls back to workspace/symbol search on import lines
-- where jdtls doesn't resolve textDocument/definition.
local M = {}
local references = require("dotfiles.lsp.references")

--- Detect if the current line is a Java import statement and return the FQCN.
--- Handles regular imports (`import com.example.MyClass;`) and
--- static imports (`import static com.example.MyClass.method;` → `com.example.MyClass`).
--- Returns nil for non-import lines.
local function parse_import_fqcn()
	local line = vim.api.nvim_get_current_line()

	-- Wildcards stay on the normal LSP path. Only named imports need the fallback.
	local fqcn = line:match("^%s*import%s+([%w%.]+)%s*;")
	if fqcn then return fqcn end

	-- A static import names a member, so drop its last segment to get the class.
	local static_path = line:match("^%s*import%s+static%s+([%w%.]+)%s*;")
	return static_path and (static_path:match("^(.+)%.[%w]+$") or static_path)
end

--- Navigate to a class definition by its FQCN using workspace/symbol search.
local function goto_class_by_fqcn(fqcn)
	if not require("project-manager.state").is_open() then return end

	-- Extract simple class name (last segment of FQCN)
	local simple_name = fqcn:match("([%w]+)$")
	if not simple_name then return vim.notify("Could not parse class name from: " .. fqcn, vim.log.levels.WARN) end

	local clients = vim.lsp.get_clients({ bufnr = 0, name = "jdtls" })
	if #clients == 0 then return vim.notify("jdtls not attached", vim.log.levels.WARN) end

	clients[1].request("workspace/symbol", { query = simple_name }, function(err, results)
		if err or not results or #results == 0 then
			return vim.notify("No workspace symbol found for: " .. simple_name, vim.log.levels.WARN)
		end

		local class_kinds = { [5] = true, [10] = true, [11] = true } -- Class, Enum, Interface
		-- Remember the first eligible simple name while looking for the exact class.
		local match
		for _, sym in ipairs(results) do
			if class_kinds[sym.kind] then
				local container = sym.containerName or ""
				local qualified = container ~= "" and container .. "." .. sym.name or sym.name
				if qualified == fqcn then
					match = sym
					break
				end
				if not match and sym.name == simple_name then match = sym end
			end
		end
		if not match then return vim.notify("No class found for: " .. fqcn, vim.log.levels.WARN) end
		vim.schedule(function() vim.lsp.util.show_document(match.location, "utf-8", { focus = true }) end)
	end)
end

--- Smart gd: on import lines, tries LSP definition then falls back to workspace/symbol.
local function smart_definition()
	local fqcn = parse_import_fqcn()
	if not fqcn then return vim.lsp.buf.definition() end

	-- Use the replies for the original cursor position, even if the user has since moved.
	local buf = vim.api.nvim_get_current_buf()
	local win = vim.api.nvim_get_current_win()
	local from = vim.fn.getpos(".")
	from[1] = buf
	local tagname = vim.fn.expand("<cword>")
	vim.lsp.buf_request_all(
		buf,
		"textDocument/definition",
		function(client) return vim.lsp.util.make_position_params(0, client.offset_encoding) end,
		function(results)
			local items = {}
			for id, response in pairs(results) do
				local result = response.result
				local client = vim.lsp.get_client_by_id(id)
				if client and type(result) == "table" and not response.err then
					local locations = vim.islist(result) and result or { result }
					vim.list_extend(items, vim.lsp.util.locations_to_items(locations, client.offset_encoding))
				end
			end
			if #items == 0 then return goto_class_by_fqcn(fqcn) end
			-- Keep the normal quickfix selection when more than one definition is available.
			vim.fn.setqflist({}, " ", { title = "Definition", items = items })
			if #items == 1 then
				-- Preserve the source location so <C-t> returns to the requesting cursor.
				vim.fn.settagstack(win, { items = { { tagname = tagname, from = from } } }, "t")
				vim.cmd.cfirst()
			else
				vim.cmd("botright copen")
			end
		end
	)
end

--- Smart gr: on import lines, tries LSP references then falls back to workspace symbols.
local function smart_references()
	if not require("project-manager.state").is_open() then return end

	local fqcn = parse_import_fqcn()
	if not fqcn then return references.open_float() end

	local simple_name = fqcn:match("([%w]+)$")
	local params = vim.lsp.util.make_position_params(0, "utf-8")
	params.context = { includeDeclaration = true }
	vim.lsp.buf_request(0, "textDocument/references", params, function(err, result)
		if not err and result and #result > 0 then
			vim.schedule(function() references.open_float() end)
		else
			-- Fall back to workspace symbols filtered by class name
			vim.schedule(function() Snacks.picker.lsp_workspace_symbols({ search = simple_name or "" }) end)
		end
	end)
end

--- Set buffer-local gd/gr overrides for Java buffers with jdtls.
function M.on_attach(bufnr)
	-- Java replaces only the navigation actions that need import-aware fallbacks,
	-- and only after jdtls has attached to this buffer.
	local function map(lhs, rhs, desc)
		vim.keymap.set("n", lhs, rhs, { buffer = bufnr, desc = "LSP/Java: " .. desc .. " (import-aware)" })
	end
	map("gd", smart_definition, "[G]oto [D]efinition")
	map("grr", smart_references, "[G]oto [R]eferences")
end

return M
