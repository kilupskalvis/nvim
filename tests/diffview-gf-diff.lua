-- Headless check that `gf` from a diffview commit range keeps showing that
-- diff in the file it opens, with the full config loaded:
--
--   nvim --headless -c "luafile tests/diffview-gf-diff.lua"
--
-- Uses a fixed range from this repo's history: bed189c..1f313a8 modifies
-- lua/plugins/ui.lua and adds tests/hover.lua. After gf the mini.diff overlay
-- is on against the range's left side (empty for an added file) and gitsigns
-- diffs against the same commit; closing the tab puts both back on the index.
--
-- Exits 0 on success, 1 with the failures printed otherwise.

local failures = {}
local function check(name, ok, detail)
	io.stdout:write(("%s %s%s\n"):format(ok and "PASS" or "FAIL", name, ok and "" or (": " .. tostring(detail))))
	if not ok then table.insert(failures, name) end
end

local LEFT, RIGHT = "bed189c", "1f313a8"
local left_full = vim.trim(vim.system({ "git", "rev-parse", LEFT }, { text = true }):wait().stdout)

local lib = require("diffview.lib")
local DiffView = require("diffview.scene.views.diff.diff_view").DiffView

local function open_range()
	vim.cmd("DiffviewOpen " .. LEFT .. ".." .. RIGHT)
	local ok = vim.wait(20000, function()
		local v = lib.get_current_view()
		return v and v:instanceof(DiffView) and v.cur_entry ~= nil and #v.files.working > 0
	end, 50)
	assert(ok, "diffview did not load")
	vim.wait(300)
	return lib.get_current_view()
end

-- Show `path` in the view, then press gf in its diff window.
local function gf_on(view, path)
	local entry
	for _, f in ipairs(view.files.working) do
		if f.path == path then entry = f end
	end
	assert(entry, "no entry for " .. path)
	view:set_file(entry)
	vim.wait(5000, function() return view.cur_entry == entry and entry.opened end, 50)
	vim.api.nvim_set_current_win(view.cur_layout:get_main_win().id)
	vim.api.nvim_feedkeys("gf", "mx", false)
	vim.wait(5000, function() return vim.api.nvim_buf_get_name(0):sub(-#path) == path end, 50)
	return vim.api.nvim_get_current_buf()
end

local function minidiff(buf) return MiniDiff.get_buf_data(buf) or {} end
local function gitsigns_base(buf)
	local c = require("gitsigns.cache").cache[buf]
	return c and c.git_obj and c.git_obj.revision
end

local function run_case(path, expected_ref)
	local view = open_range()
	local buf = gf_on(view, path)
	check(path .. ": gf opened the file", vim.api.nvim_buf_get_name(buf):sub(-#path) == path, vim.api.nvim_buf_get_name(buf))

	vim.wait(5000, function() return minidiff(buf).ref_text == expected_ref end, 50)
	check(path .. ": overlay compares with " .. LEFT, minidiff(buf).ref_text == expected_ref, #(minidiff(buf).ref_text or ""))
	check(path .. ": overlay is on", minidiff(buf).overlay == true, minidiff(buf).overlay)
	vim.wait(5000, function() return gitsigns_base(buf) == left_full end, 50)
	check(path .. ": gitsigns base is " .. LEFT, gitsigns_base(buf) == left_full, gitsigns_base(buf))

	vim.cmd("tabclose")
	vim.wait(5000, function() return gitsigns_base(buf) == nil end, 50)
	if vim.api.nvim_buf_is_valid(buf) then
		check(path .. ": tab close turns the overlay off", minidiff(buf).overlay ~= true, minidiff(buf).overlay)
		check(path .. ": tab close resets gitsigns base", gitsigns_base(buf) == nil, gitsigns_base(buf))
		check(path .. ": tab close drops the pinned source", vim.b[buf].minidiff_config == nil, vim.inspect(vim.b[buf].minidiff_config))
	end

	for _, v in ipairs({ unpack(lib.views) }) do
		pcall(function()
			v:close()
			lib.dispose_view(v)
		end)
	end
	vim.cmd("silent! %bwipeout!")
	vim.wait(200)
end

local ui_at_left = vim.system({ "git", "show", LEFT .. ":lua/plugins/ui.lua" }, { text = true }):wait().stdout
run_case("lua/plugins/ui.lua", ui_at_left)
run_case("tests/hover.lua", "")

vim.cmd(#failures == 0 and "qa!" or "cq!")
