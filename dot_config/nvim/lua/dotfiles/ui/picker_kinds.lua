-- Blink source for Snacks picker search boxes: completes `kind:<Kind>` filters
-- from the kinds the open picker actually holds, so symbol pickers can be
-- narrowed to functions, variables, constants, ... without remembering names.

local source = {}

function source.new()
	return setmetatable({}, { __index = source })
end

-- The picker owning this input buffer; other open pickers must not leak kinds in.
local function picker_for(buf)
	for _, picker in ipairs(Snacks.picker.get({ tab = false })) do
		if picker.input and picker.input.win and picker.input.win.buf == buf then
			return picker
		end
	end
end

-- Blink's <CR> mapping calls this so one Enter opens the selected item.
function source.confirm()
	local picker = picker_for(vim.api.nvim_get_current_buf())
	if picker then
		picker:action("confirm")
	end
end

-- Count kinds over the unfiltered finder items: the filtered list would shrink
-- to the kind being typed and hide the alternatives.
local function kind_counts(picker)
	local items = picker.finder and picker.finder.items or picker:items()
	local counts = {}
	for _, item in ipairs(items) do
		if type(item.kind) == "string" then
			counts[item.kind] = (counts[item.kind] or 0) + 1
		end
	end
	return counts
end

-- Typing ":" after "kind" should reopen the menu immediately.
function source:get_trigger_characters()
	return { ":" }
end

function source:enabled()
	return vim.bo.filetype == "snacks_picker_input"
end

function source:get_completions(ctx, callback)
	local col = ctx.cursor[2]
	-- The current whitespace-separated term; a leading "!" (inverse match) stays.
	local term = ctx.line:sub(1, col):match("(%S*)$"):gsub("^!", "")
	local prefix = "kind:"
	-- Only offer kinds while the term is "kind:..." or still spelling "kind",
	-- so ordinary searches never get a popup.
	local wants = term ~= "" and (vim.startswith(term, prefix) or vim.startswith(prefix, term))
	local picker = wants and picker_for(ctx.bufnr)
	if not picker then
		callback({ items = {}, is_incomplete_forward = false, is_incomplete_backward = false })
		return
	end

	local CompletionItemKind = vim.lsp.protocol.CompletionItemKind
	local items = {}
	for kind, count in pairs(kind_counts(picker)) do
		local label = prefix .. kind
		items[#items + 1] = {
			label = label,
			filterText = label,
			-- Reuse LSP completion kinds where they exist so the menu shows the
			-- matching icon; symbol-only kinds (Object, Key, ...) fall back.
			kind = CompletionItemKind[kind] or CompletionItemKind.Keyword,
			labelDetails = { description = tostring(count) },
			-- Replace the whole term, not just blink's keyword after the colon.
			textEdit = {
				newText = label,
				range = {
					start = { line = ctx.cursor[1] - 1, character = col - #term },
					["end"] = { line = ctx.cursor[1] - 1, character = col },
				},
			},
		}
	end
	callback({ items = items, is_incomplete_forward = false, is_incomplete_backward = false })
end

return source
