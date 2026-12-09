-- Headless check of the mini.diff inline overlay, with the full config loaded:
--
--   nvim --headless -c "luafile tests/inline-diff-overlay.lua"
--
-- <leader>go toggles a whole-buffer inline diff; mini.diff maps nothing else,
-- so gitsigns keeps ]h/[h and the gutter.
--
-- Edits README.md in the buffer only; nothing is written to disk.
--
-- Exits 0 on success, 1 with the failures printed otherwise.

local failures = {}
local function check(name, ok, detail)
	io.stdout:write(("%s %s%s\n"):format(ok and "PASS" or "FAIL", name, ok and "" or (": " .. tostring(detail))))
	if not ok then table.insert(failures, name) end
end
local function feed(keys) vim.api.nvim_feedkeys(vim.keycode(keys), "mx", false) end

-- Overlay extmarks are drawn by a decoration provider, which only runs with a
-- UI attached; headless, check mini.diff's overlay state instead.
local function overlay() return MiniDiff.get_buf_data(0).overlay end

vim.cmd("edit README.md")
vim.api.nvim_buf_set_lines(0, 0, 1, false, { "changed first line" })

local has_hunks = vim.wait(5000, function()
	local data = MiniDiff.get_buf_data(0)
	return data ~= nil and data.hunks ~= nil and #data.hunks > 0
end, 50)
check("mini.diff sees the edit against git", has_hunks, vim.inspect(MiniDiff.get_buf_data(0)))

feed("<leader>go")
check("<leader>go turns the overlay on", overlay() == true, overlay())

feed("<leader>go")
check("<leader>go again turns it off", overlay() == false, overlay())

-- gitsigns runs on_attach (which sets ]h) asynchronously, after its status.
vim.wait(5000, function() return vim.fn.maparg("]h", "n") ~= "" end, 50)
check("]h is still gitsigns' buffer-local map", vim.fn.maparg("]h", "n", false, true).buffer == 1)
check("mini.diff leaves gh unmapped", vim.fn.maparg("gh", "n") == "")

vim.cmd(#failures == 0 and "qa!" or "cq!")
