-- Declarative key data for lazy.nvim triggers: every binding here belongs to a
-- plugin that must stay unloaded until the key is pressed, so lazy needs the
-- lhs list before the plugin exists. Specs read this through a function, so
-- importing a spec never loads this file.
--
-- Only user-facing bindings live here. A plugin's internal key table (blink's
-- completion keys, a picker's window keys) stays in that plugin's own spec.
-- Bindings that are always live are in keymaps/init.lua.
local M = {}

-- Resolve plugins and the active project only when the user presses a key.
local function plugin_action(module, method)
	return function() require(module)[method]() end
end

local function git_picker(name)
	return function() Snacks.picker[name]({ cwd = require("project-manager.root").current() }) end
end

local function lazygit() Snacks.lazygit({ cwd = require("project-manager.root").current() }) end

M.snacks = {
	{ "<leader>z", function() Snacks.zen() end, desc = "Toggle Zen Mode" },
	{ "<leader>.", function() Snacks.scratch() end, desc = "Toggle Scratch Buffer" },
	{ "<leader>>", function() Snacks.scratch.select() end, desc = "Select Scratch Buffer" },
	{ "<leader>gg", lazygit, desc = "Lazygit" },
	{ "<leader>gf", git_picker("git_status"), desc = "Git changed files" },
	{ "<leader>gp", git_picker("gh_pr"), desc = "GitHub pull requests" },
	{ "<leader>gi", git_picker("gh_issue"), desc = "GitHub issues" },
}

function M.harpoon()
	-- Project changes can select a different list between two keypresses.
	local function mark(method)
		return function()
			local list = require("harpoon"):list()
			list[method](list)
		end
	end
	local function menu()
		local harpoon = require("harpoon")
		harpoon.ui:toggle_quick_menu(harpoon:list())
	end
	local keys = {
		-- Keep the marks prefix free so adding a file never waits.
		{ "<leader>ma", mark("add"), desc = "Marks: Add current file" },
		{ "<leader>mm", menu, desc = "Marks: Open Harpoon menu" },
		{ "<leader>mp", mark("prev"), desc = "Marks: Previous file" },
		{ "<leader>mn", mark("next"), desc = "Marks: Next file" },
		{ "<leader><leader>", menu, desc = "Marks: Open Harpoon menu" },
	}
	for slot = 1, 9 do
		-- Look the list up on each press, for the same reason as mark() above.
		local function open() require("harpoon"):list():select(slot) end
		table.insert(keys, { "<leader>" .. slot, open, desc = "Harpoon: Go to file " .. slot })
	end
	return keys
end

M.flash = {
	{ "s", mode = { "n", "x", "o" }, plugin_action("flash", "jump"), desc = "Flash" },
	{ "S", mode = { "n", "x", "o" }, plugin_action("flash", "treesitter"), desc = "Flash Treesitter" },
	{ "r", mode = "o", plugin_action("flash", "remote"), desc = "Remote Flash" },
	{ "R", mode = { "o", "x" }, plugin_action("flash", "treesitter_search"), desc = "Treesitter Search" },
	{ "<c-s>", mode = "c", plugin_action("flash", "toggle"), desc = "Toggle Flash Search" },
}

M.overseer = {
	{ "<leader>or", "<Cmd>OverseerRun<CR>", desc = "Overseer: Run task" },
	{
		"<leader>ol",
		function()
			-- Rerun the most recently finished task without interrupting any active task.
			local overseer = require("overseer")
			local tasks = overseer.list_tasks({
				status = { overseer.STATUS.SUCCESS, overseer.STATUS.FAILURE, overseer.STATUS.CANCELED },
				sort = require("overseer.task_list").sort_finished_recently,
			})
			if #tasks == 0 then return vim.notify("No finished tasks to rerun", vim.log.levels.WARN) end
			overseer.run_action(tasks[1], "restart")
		end,
		desc = "Overseer: Rerun last finished task",
	},
	{ "<leader>ot", "<Cmd>OverseerToggle<CR>", desc = "Overseer: Toggle tasks" },
	{ "<leader>os", "<Cmd>OverseerShell<CR>", desc = "Overseer: Run shell command" },
	{ "<leader>oa", "<Cmd>OverseerTaskAction<CR>", desc = "Overseer: Task action" },
}

local function neotest_action(section, action, get_argument)
	return function()
		local callback = require("neotest")[section][action]
		if get_argument then
			callback(get_argument())
		else
			callback()
		end
	end
end

-- Build arguments per press: the file changes, and Neotest may edit the table it is given.
local function current_file() return vim.fn.expand("%") end
local function with_debugger() return { strategy = "dap" } end
local function and_enter() return { enter = true } end

M.neotest = {
	{ "<leader>tl", neotest_action("run", "run_last"), desc = "Test: Rerun last (same strategy)" },
	{ "<leader>tt", neotest_action("run", "run"), desc = "Test: Run nearest" },
	{ "<leader>tf", neotest_action("run", "run", current_file), desc = "Test: Run file" },
	{ "<leader>td", neotest_action("run", "run", with_debugger), desc = "Test: Debug nearest" },
	{ "<leader>to", neotest_action("output", "open", and_enter), desc = "Test: Output" },
	{ "<leader>tO", neotest_action("output_panel", "toggle"), desc = "Test: Output panel" },
	{ "<leader>tS", neotest_action("run", "stop"), desc = "Test: Stop" },
	{ "<leader>vt", neotest_action("summary", "toggle"), desc = "View: Tests" },
}

M.dap = {
	{
		"<leader>dB",
		function()
			vim.ui.input({ prompt = "Breakpoint condition: " }, function(condition)
				if condition and vim.trim(condition) ~= "" then require("dap").set_breakpoint(condition) end
			end)
		end,
		desc = "Conditional breakpoint",
	},
	{ "<leader>db", plugin_action("dap", "toggle_breakpoint"), desc = "Toggle breakpoint" },
	{ "<leader>dc", plugin_action("dap", "continue"), desc = "Continue / Start" },
	{ "<leader>do", plugin_action("dap", "step_over"), desc = "Step over" },
	{ "<leader>di", plugin_action("dap", "step_into"), desc = "Step into" },
	{ "<leader>dO", plugin_action("dap", "step_out"), desc = "Step out" },
	{ "<leader>dr", function() require("dap").repl.toggle() end, desc = "Toggle REPL" },
	{ "<leader>dl", plugin_action("dap", "run_last"), desc = "Run last" },
	{ "<leader>dx", plugin_action("dap", "terminate"), desc = "Terminate" },
}

M.dapui = {
	{ "<leader>vd", plugin_action("dotfiles.ui.dap", "toggle"), desc = "View: Debug" },
	{ "<leader>de", plugin_action("dapui", "eval"), mode = { "n", "v" }, desc = "Eval expression" },
}

-- <leader>s is the document-symbol picker, so snippets take the free i
-- ("insert") group.
M.scissors = {
	{ "<leader>ie", plugin_action("scissors", "editSnippet"), desc = "Snippet: Edit" },
	-- In visual mode the selection prefills the new snippet's body.
	{ "<leader>ia", plugin_action("scissors", "addNewSnippet"), mode = { "n", "x" }, desc = "Snippet: Add" },
}

-- Search-and-replace covers the same root <leader>fg greps, so a project
-- entered from a subdirectory still rewrites the whole project. Without a
-- project root grug-far falls back to Neovim's cwd.
local function grug_far_prefills(prefills)
	local root = require("project-manager.root").project_search()
	if root and vim.fs.normalize(root) ~= vim.fs.normalize(vim.fn.getcwd()) then
		-- The Paths input splits on spaces, so escape any inside the root.
		prefills.paths = (root:gsub(" ", "\\ "))
	end
	return prefills
end

-- r for replace; <leader>lr stays the LSP symbol rename.
local function replace_word()
	require("grug-far").open({ prefills = grug_far_prefills({ search = vim.fn.expand("<cword>") }) })
end
local function replace_selection() require("grug-far").with_visual_selection({ prefills = grug_far_prefills({}) }) end

M.grug_far = {
	{ "<leader>r", replace_word, desc = "Search and replace in project" },
	{ "<leader>r", replace_selection, mode = "x", desc = "Search and replace selection in project" },
}

local function format() require("conform").format({ async = true, lsp_format = "fallback" }) end
M.conform = { { "<leader>lf", format, mode = { "n", "x" }, desc = "LSP: Format buffer or selection" } }

local function sidekick_action(action, opts)
	return function() require("sidekick.cli")[action](opts) end
end

local function project_agent(name)
	return function() require("dotfiles.ui.agent_tabs").toggle(name) end
end

-- Claude and Codex get their own keys, which open this project's agent without asking.
M.sidekick = {
	{ "<leader>aa", sidekick_action("toggle"), desc = "AI: Toggle agent" },
	{ "<leader>ac", project_agent("claude"), desc = "AI: Claude" },
	{ "<leader>ax", project_agent("codex"), desc = "AI: Codex" },
	-- Also reaches agents still running for other projects. Hide the ones that are not
	-- installed; the full list is mostly unusable here.
	{ "<leader>as", sidekick_action("select", { filter = { installed = true } }), desc = "AI: Select agent" },
	{ "<leader>ad", sidekick_action("close"), desc = "AI: Detach agent" },
	{ "<leader>at", sidekick_action("send", { msg = "{this}" }), mode = { "n", "x" }, desc = "AI: Send this" },
	{ "<leader>af", sidekick_action("send", { msg = "{file}" }), desc = "AI: Send file" },
	{ "<leader>av", sidekick_action("send", { msg = "{selection}" }), mode = "x", desc = "AI: Send selection" },
	{ "<leader>ap", sidekick_action("prompt"), mode = { "n", "x" }, desc = "AI: Pick a prompt" },
}

return M
