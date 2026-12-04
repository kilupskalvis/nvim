-- Headless check for completion with the full config loaded:
--
--   nvim --headless -c "luafile tests/completion.lua"
--
-- 1. rust-analyzer offers println! inside a Cargo crate.
-- 2. Typing on the : command line shows the completion menu without Tab,
--    and Enter still runs the typed command.
--
-- Exits 0 on success, 1 with the failures printed otherwise.

local failures = {}
local function check(name, ok, detail)
	io.stdout:write(("%s %s%s\n"):format(ok and "PASS" or "FAIL", name, ok and "" or (": " .. tostring(detail))))
	if not ok then table.insert(failures, name) end
end

local root = vim.fn.getcwd() .. "/tests/fixtures"

-- Labels rust-analyzer offers after `prin` on line 2. Retries while the
-- server is still loading the workspace (empty answers until then).
local function rust_labels(file)
	vim.cmd("edit " .. file)
	local buf = vim.api.nvim_get_current_buf()
	local attached = vim.wait(
		20000,
		function() return #vim.lsp.get_clients({ bufnr = buf, name = "rust_analyzer" }) > 0 end,
		100
	)
	if not attached then return nil, "rust_analyzer did not attach" end
	local params = { textDocument = { uri = vim.uri_from_bufnr(buf) }, position = { line = 1, character = 8 } }
	local labels = {}
	vim.wait(60000, function()
		local res = vim.lsp.buf_request_sync(buf, "textDocument/completion", params, 5000) or {}
		for _, r in pairs(res) do
			local items = r.result and (r.result.items or r.result) or {}
			for _, item in ipairs(items) do
				labels[item.label] = true
			end
		end
		return labels["println!(…)"] ~= nil
	end, 1000)
	return labels
end

local labels, err = rust_labels(root .. "/rust-crate/src/main.rs")
check(
	"rust: println! offered in a Cargo crate",
	labels and labels["println!(…)"],
	err or vim.inspect(vim.tbl_keys(labels or {}))
)

-- Command line: type `:ech` and look for blink's menu while still in the
-- cmdline. The timer fires while Neovim waits for the next key.
local shown = false
vim.defer_fn(function()
	shown = require("blink.cmp").is_menu_visible()
	vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "n", false)
end, 1000)
vim.api.nvim_feedkeys(":ech", "tx!", false)
check("cmdline: menu shows while typing", shown, "no completion menu after typing :ech")

-- Enter runs what was typed, not a preselected menu item.
vim.g.completion_test = nil
vim.defer_fn(function() vim.api.nvim_feedkeys(vim.keycode("<CR>"), "n", false) end, 1000)
vim.api.nvim_feedkeys(":let g:completion_test = 1", "tx!", false)
check("cmdline: Enter runs the typed command", vim.g.completion_test == 1, vim.inspect(vim.g.completion_test))

vim.cmd(#failures == 0 and "qa!" or "cq!")
