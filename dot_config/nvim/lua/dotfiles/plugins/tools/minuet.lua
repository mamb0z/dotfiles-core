-- local fill-in-the-middle completion through ollama, used instead of Copilot
-- when init.lua sets vim.g.ai_completion = "minuet". The blink provider is
-- declared in plugins/lsp/blink.lua; setup.zsh creates the gateway container.

-- Minuet uses the gateway container created by setup.zsh; it does not probe or switch servers.
local gateway_url = "http://127.0.0.1:4000"
-- Must match a model installed on the upstream Ollama; a missing one just yields no completions.
local gateway_model = "ollama/qwen2.5-coder:3b"
local api_key = vim.env.NVIM_OLLAMA_API_KEY
if not api_key or api_key == "" then
	-- Machines without gateway setup have no key file; Minuet still targets the same container URL.
	local ok, secret_lines = pcall(vim.fn.readfile, vim.fn.expand("~/.config/ai-gateway/secrets.env"))
	for _, line in ipairs(ok and secret_lines or {}) do
		api_key = line:match("^AI_GATEWAY_KEY=(.+)$")
		if api_key then
			break
		end
	end
end

-- curl takes the key from a header file rather than its argv, where any local
-- user could read it with ps. Neovim's per-session tempdir is mode 700 and is
-- removed on exit; the file itself is made owner-only as well.
local auth_header
if api_key then
	auth_header = vim.fn.tempname()
	vim.fn.writefile({ "Authorization: Bearer " .. api_key }, auth_header)
	vim.uv.fs_chmod(auth_header, tonumber("600", 8))
end
return {
	{
		"milanglacier/minuet-ai.nvim",
		dependencies = { "nvim-lua/plenary.nvim" },
		-- A preview window is read-only, so completion there is wasted inference.
		enabled = not vim.g.nvim_preview and vim.g.ai_completion == "minuet",
		lazy = true,
		opts = {
			-- Completions run constantly, so their notices and errors stay out of the messages.
			notify = false,
			-- Recheck pauses before a deferred completion can send its inference request.
			enable_predicates = {
				function()
					return not vim.g.ai_completion_disabled and not vim.b.ai_completion_disabled
				end,
			},
			-- The base (not instruct) model speaks the FIM template that ollama's
			-- OpenAI-compatible /v1/completions endpoint expects.
			provider = "openai_fim_compatible",
			-- A small local model gives one usable candidate; more only add latency.
			n_completions = 1,
			-- Characters of surrounding code sent per request. Small keeps a
			-- small model fast and inside its useful attention range.
			context_window = 1024,
			-- Keep the gateway key in a private file instead of curl's process arguments.
			curl_extra_args = function()
				return auth_header and { "-H", "@" .. auth_header } or {}
			end,
			provider_options = {
				openai_fim_compatible = {
					-- minuet requires a non-empty key; ollama ignores it.
					api_key = function()
						return api_key or "ollama"
					end,
					name = "Ollama",
					end_point = gateway_url .. "/v1/completions",
					model = gateway_model,
					-- minuet would put the key on curl's argv as -H; drop that header,
					-- since curl_extra_args sends it from a file instead.
					transform = {
						function(data)
							if auth_header then
								data.headers.Authorization = nil
							end
							return data
						end,
					},
					optional = {
						max_tokens = 64,
						top_p = 0.9,
					},
				},
			},
		},
		config = function(_, opts)
			require("minuet").setup(opts)
		end,
	},
}
