-- Headless check that deleted text can be pasted, with the full config loaded:
--
--   nvim --headless -c "luafile tests/delete-paste.lua"
--
-- d cuts (visual and dd), so p puts it back; c and x still don't touch what p
-- pastes.
--
-- Exits 0 on success, 1 with the failures printed otherwise.

local failures = {}
local function check(name, ok, detail)
	io.stdout:write(("%s %s%s\n"):format(ok and "PASS" or "FAIL", name, ok and "" or (": " .. tostring(detail))))
	if not ok then table.insert(failures, name) end
end
-- Registers only, not the system clipboard: the result doesn't depend on
-- (or overwrite) whatever is on the clipboard.
vim.o.clipboard = ""
-- No shada: this run's registers and yank history don't leak into yours.
vim.o.shada = ""

local function feed(keys) vim.api.nvim_feedkeys(vim.keycode(keys), "mx", false) end
local function lines() return vim.api.nvim_buf_get_lines(0, 0, -1, false) end
local function reset(l, cursor)
	vim.cmd("enew!")
	vim.api.nvim_buf_set_lines(0, 0, -1, false, l)
	vim.api.nvim_win_set_cursor(0, cursor)
end

-- v + d, then p at the end of the line.
reset({ "hello world" }, { 1, 0 })
feed("ved$p")
check("v d then p pastes the deleted text", lines()[1] == " worldhello", lines()[1])

-- dd + p moves a line down.
reset({ "one", "two", "three" }, { 1, 0 })
feed("ddp")
check("dd then p pastes the deleted line", vim.deep_equal(lines(), { "two", "one", "three" }), vim.inspect(lines()))

-- c and x leave the paste register alone.
reset({ "keep word" }, { 1, 0 })
feed("yiw")
feed("wcwnew<Esc>")
feed("0x")
feed("$p")
check("c and x don't replace what p pastes", lines()[1] == "eep newkeep", lines()[1])

vim.cmd(#failures == 0 and "qa!" or "cq!")
