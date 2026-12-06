-- Headless check for <leader>k hover with the full config loaded:
--
--   nvim --headless -c "luafile tests/hover.lua"
--
-- Hover is Neovim's own float with the shared rounded
-- border; blink's windows use the same border color; <leader>k again enters
-- the hover; q closes it from inside or from the code window, and still
-- records macros when no hover is open.
--
-- noice only loads with a UI attached, so its hover takeover (now off in
-- ui.lua) can't be exercised here.
--
-- Exits 0 on success, 1 with the failures printed otherwise.

local failures = {}
local function check(name, ok, detail)
	io.stdout:write(("%s %s%s\n"):format(ok and "PASS" or "FAIL", name, ok and "" or (": " .. tostring(detail))))
	if not ok then table.insert(failures, name) end
end
local function feed(keys) vim.api.nvim_feedkeys(vim.keycode(keys), "mx", false) end

local link = function(g) return vim.api.nvim_get_hl(0, { name = g, link = true }).link end
check("winborder is rounded", vim.o.winborder == "rounded", vim.o.winborder)
check("blink menu border uses FloatBorder", link("BlinkCmpMenuBorder") == "FloatBorder", link("BlinkCmpMenuBorder"))
check("blink docs border uses FloatBorder", link("BlinkCmpDocBorder") == "FloatBorder", link("BlinkCmpDocBorder"))

-- Open the Rust fixture, put the cursor on `main`, and press <leader>k until
-- rust-analyzer has loaded and answers with a hover.
vim.cmd("edit tests/fixtures/rust-crate/src/main.rs")
local buf = vim.api.nvim_get_current_buf()
local code_win = vim.api.nvim_get_current_win()
vim.wait(20000, function() return #vim.lsp.get_clients({ bufnr = buf, name = "rust_analyzer" }) > 0 end, 100)
vim.api.nvim_win_set_cursor(0, { 1, 4 })
local function hover_win()
	local w = vim.b[buf].lsp_floating_preview
	return w and vim.api.nvim_win_is_valid(w) and w or nil
end
local function open_hover()
	vim.wait(60000, function()
		if hover_win() then return true end
		feed("<leader>k")
		return vim.wait(3000, function() return hover_win() ~= nil end, 100)
	end, 500)
	return hover_win()
end

local win = open_hover()
check("<leader>k opens Neovim's own hover", win, "no hover window")
if win then
	local rounded = { "╭", "─", "╮", "│", "╯", "─", "╰", "│" }
	local border = vim.api.nvim_win_get_config(win).border
	check("hover has the rounded border", vim.deep_equal(border, rounded), vim.inspect(border))
	local text = table.concat(vim.api.nvim_buf_get_lines(vim.api.nvim_win_get_buf(win), 0, -1, false), "\n")
	check("hover shows rust-analyzer's docs", text:find("fn main", 1, true), text)

	-- The second press asks the server again; focus moves when it answers.
	feed("<leader>k")
	vim.wait(5000, function() return vim.api.nvim_get_current_win() == win end, 50)
	check("second <leader>k enters the hover", vim.api.nvim_get_current_win() == win, "cursor stayed in the code")
	feed("q")
	vim.wait(200)
	check("q inside the hover closes it", not vim.api.nvim_win_is_valid(win), "hover still open")
	vim.api.nvim_set_current_win(code_win)

	win = open_hover()
	feed("q")
	vim.wait(200)
	check(
		"q in the code window closes the hover",
		win and not vim.api.nvim_win_is_valid(win) and vim.fn.reg_recording() == "",
		"hover still open or a macro started"
	)
end

feed("qa")
local recording = vim.fn.reg_recording()
feed("q")
check("q records a macro when no hover is open", recording == "a", ("recording register: %q"):format(recording))

vim.cmd(#failures == 0 and "qa!" or "cq!")
