-- Headless check that long lines and diagnostics stay inside a narrow window
-- (half a tmux window), with the full config loaded. The cursor line's
-- diagnostic shows in full; other lines show errors but not warnings.
--
--   nvim --headless -c "luafile tests/diagnostics-wrap.lua"
--
-- Exits 0 on success, 1 with the screen and failures printed otherwise.

local failures = {}
local function check(name, ok, detail)
	io.stdout:write(("%s %s%s\n"):format(ok and "PASS" or "FAIL", name, ok and "" or (": " .. tostring(detail))))
	if not ok then table.insert(failures, name) end
end

vim.o.columns, vim.o.lines = 50, 20
vim.cmd("enew")
vim.api.nvim_buf_set_lines(0, 0, -1, false, {
	"    let value = compute_something(first_argument, second_argument);",
	"    a();",
	"    b();",
	"    c();",
	"    d();",
	"    other_line();",
	"    unused_thing();",
})
-- tiny-inline-diagnostic attaches to a buffer on LspAttach. No server runs
-- here, so fire that event for the plugin's own group only (the config's
-- LspAttach handler expects a real client).
vim.api.nvim_exec_autocmds("LspAttach", { group = "TinyInlineDiagnosticAutocmds", buffer = 0 })
local message = "mismatched types: expected u32, found String because the function returns a String"
local ns = vim.api.nvim_create_namespace("diagnostics_wrap_test")
local E, W = vim.diagnostic.severity.ERROR, vim.diagnostic.severity.WARN
-- The other-line diagnostics sit below the rows the cursor line's wrapped
-- message covers; the plugin hides any that fall inside them.
vim.diagnostic.set(ns, 0, {
	{ lnum = 0, col = 4, severity = E, message = message },
	{ lnum = 5, col = 4, severity = E, message = "cannot find otherline" },
	{ lnum = 6, col = 4, severity = W, message = "unused warnthing" },
})
vim.api.nvim_win_set_cursor(0, { 1, 4 })
vim.api.nvim_exec_autocmds("CursorMoved", {})
vim.wait(500)
vim.cmd("redraw!")

local rows = {}
for r = 1, vim.o.lines - 2 do
	local s = {}
	for c = 1, vim.o.columns do
		s[#s + 1] = vim.fn.screenstring(r, c)
	end
	rows[#rows + 1] = table.concat(s)
end
local screen = table.concat(rows, "\n")
-- Words of the message and code may be split across rows; compare without whitespace.
local flat = screen:gsub("%s", "")

check("code: long line wraps instead of running off screen", flat:find("second_argument);", 1, true), screen)
-- The plugin draws connector glyphs (│ └) between wrapped rows, so look for
-- the message's words in order rather than the exact string.
local pos, all_words = 1, true
for word in message:gmatch("%S+") do
	local s, e = flat:find(word, pos, true)
	if not s then
		all_words = false
		break
	end
	pos = e + 1
end
check("diagnostic: full message visible", all_words, screen)
check("diagnostic: error on another line visible", flat:find("cannotfind", 1, true), screen)
check("diagnostic: warning on another line hidden", not flat:find("warnthing", 1, true), screen)

if #failures > 0 then io.stdout:write(screen .. "\n") end
vim.cmd(#failures == 0 and "qa!" or "cq!")
