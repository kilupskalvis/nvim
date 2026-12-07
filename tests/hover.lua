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
-- The test edits the fixture buffer; no swap file if it's ever killed.
vim.o.swapfile = false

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

-- Scrollbar: hover `println!` (long docs, taller than the float). blink's
-- thumb is a float with the BlinkCmpScrollBarThumb highlight, placed relative
-- to the hover; it moves when the hover scrolls and goes away with it.
local function thumb_for(target)
	for _, w in ipairs(vim.api.nvim_list_wins()) do
		local cfg = vim.api.nvim_win_get_config(w)
		if
			cfg.relative == "win"
			and cfg.win == target
			and vim.wo[w].winhighlight:find("BlinkCmpScrollBarThumb", 1, true)
		then
			return w
		end
	end
end
local function finish()
	feed("qa")
	local recording = vim.fn.reg_recording()
	feed("q")
	check("q records a macro when no hover is open", recording == "a", ("recording register: %q"):format(recording))
	vim.cmd(#failures == 0 and "qa!" or "cq!")
end

-- The rest runs in timer steps so Neovim's main loop runs in between, as it
-- does between keypresses: it reports the test's cursor move before the
-- hover opens (a stale CursorMoved would close it) and fires WinScrolled,
-- which moves the scrollbar. A running script never reaches the main loop.
local function step(fn)
	vim.defer_fn(function()
		local ok, err = pcall(fn)
		if not ok then
			check("scroll checks ran without error", false, err)
			finish()
		end
	end, 300)
end
-- Screen rows scrolled past in `w`: lines above its top, minus rows hidden
-- by conceal (markdown code fences).
local function rows_scrolled(w)
	local top = vim.fn.line("w0", w)
	if top <= 1 then return 0 end
	return vim.api.nvim_win_text_height(w, { start_row = 0, end_row = top - 2 }).all
end
local function press(keys) vim.api.nvim_feedkeys(vim.keycode(keys), "m", false) end

vim.api.nvim_buf_set_lines(buf, 1, 2, false, { '    println!("x");' })
vim.api.nvim_win_set_cursor(code_win, { 2, 6 })
step(function()
	win = open_hover()
	local thumb
	if win then vim.wait(2000, function()
		thumb = thumb_for(win)
		return thumb ~= nil
	end, 50) end
	local lines = win and vim.api.nvim_buf_line_count(vim.api.nvim_win_get_buf(win))
	check(
		"println! hover is taller than its window",
		win and lines > vim.api.nvim_win_get_height(win),
		"nothing to scroll"
	)
	check("hover shows blink's scrollbar thumb", thumb, "no thumb window")
	if not (win and thumb) then return finish() end

	-- Like blink: Ctrl-d / Ctrl-u from the code window, 4 lines, cursor stays put.
	local row_before = vim.api.nvim_win_get_config(thumb).row
	press("<C-d>")
	step(function()
		-- 4 Ctrl-e steps; the first only moves past the hidden ```rust line the
		-- hover starts with, so 3 or 4 rows move on screen.
		local rows = rows_scrolled(win)
		check("Ctrl-d scrolls the hover down up to 4 rows", rows >= 3 and rows <= 4, ("%d rows"):format(rows))
		check("Ctrl-d leaves the cursor in the code", vim.api.nvim_get_current_win() == code_win, "focus moved")
		local row_after = vim.api.nvim_win_get_config(thumb).row
		check(
			"thumb moves when the hover scrolls",
			row_after > row_before,
			("row %s -> %s"):format(row_before, row_after)
		)
		press("<C-u>")
		step(function()
			check("Ctrl-u scrolls it back", rows_scrolled(win) == 0, ("%d rows"):format(rows_scrolled(win)))
			press("q")
			step(function()
				check("thumb closes with the hover", not vim.api.nvim_win_is_valid(thumb), "thumb still open")
				local desc = vim.fn.maparg("<C-d>", "n", false, true).desc or ""
				check(
					"without a hover Ctrl-d is still multicursor",
					desc:find("add cursor on next match", 1, true),
					desc
				)
				finish()
			end)
		end)
	end)
end)
