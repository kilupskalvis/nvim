-- Headless check for visual `gd` in the diffview file-history panel.
-- Runs against this repo's own history with the full config loaded:
--
--   nvim --headless -c "luafile tests/diffview-select-commits.lua"
--
-- Exits 0 on success, 1 with the failures printed otherwise.

local failures = {}
local function check(name, ok, detail)
	io.stdout:write(("%s %s%s\n"):format(ok and "PASS" or "FAIL", name, ok and "" or (": " .. tostring(detail))))
	if not ok then table.insert(failures, name) end
end

local function git(...)
	local out = vim.system({ "git", ... }, { text = true }):wait()
	return vim.trim(out.stdout or "")
end

local lib = require("diffview.lib")
local FileHistoryView = require("diffview.scene.views.file_history.file_history_view").FileHistoryView
local DiffView = require("diffview.scene.views.diff.diff_view").DiffView

-- Open the whole-repo history and wait until a few commits are rendered.
local function open_history()
	vim.cmd("DiffviewFileHistory")
	local ok = vim.wait(20000, function()
		local v = lib.get_current_view()
		return v and v:instanceof(FileHistoryView) and #v.panel.entries >= 5 and v.panel:is_open()
	end, 50)
	assert(ok, "file history did not load")
	-- Let the panel finish rendering what it has.
	vim.wait(300)
	return lib.get_current_view()
end

-- First panel line whose component is `name` and belongs to log entry `idx`.
local function line_of(view, idx, name)
	local panel = view.panel
	local entry = panel.entries[idx]
	for l = 1, vim.api.nvim_buf_line_count(panel.bufid) do
		local comp = panel.components.comp:get_comp_on_line(l)
		if comp and comp.name == name and comp.parent.context == entry then return l end
	end
end

-- Visually select from line a to line b in the panel and press gd.
local function select_and_gd(view, a, b)
	local panel = view.panel
	vim.api.nvim_set_current_win(panel.winid)
	vim.api.nvim_win_set_cursor(panel.winid, { a, 0 })
	local motion = b > a and ((b - a) .. "j") or (b < a and ((a - b) .. "k") or "")
	vim.api.nvim_feedkeys("V" .. motion .. "gd", "mx", false)
	local ok = vim.wait(20000, function()
		local v = lib.get_current_view()
		return v and v:instanceof(DiffView) and v.left and v.right
	end, 50)
	return ok and lib.get_current_view() or nil
end

local function close_all()
	for _, v in ipairs({ unpack(lib.views) }) do
		pcall(function()
			v:close()
			lib.dispose_view(v)
		end)
	end
	vim.wait(200)
end

-- Case 1: a selection starting on a file line of the newest commit (entry 1
-- is expanded by default) and ending on the header of entry 3 opens
-- entry3^..entry1.
do
	local view = open_history()
	local e1, e3 = view.panel.entries[1].commit.hash, view.panel.entries[3].commit.hash
	local from = line_of(view, 1, "files") or line_of(view, 1, "commit")
	local to = line_of(view, 3, "commit")
	check("case1 lines found", from and to, ("from=%s to=%s"):format(tostring(from), tostring(to)))
	local dv = from and to and select_and_gd(view, from, to)
	check("case1 opened a DiffView", dv ~= nil, "no DiffView opened")
	if dv then
		check("case1 right is newest", dv.right.commit == e1, dv.right.commit)
		check("case1 left is oldest^", dv.left.commit == git("rev-parse", e3 .. "^"), dv.left.commit)
	end
	close_all()
end

-- Case 2: selecting a single commit header behaves like normal-mode gd.
do
	local view = open_history()
	local e2 = view.panel.entries[2].commit.hash
	local l = line_of(view, 2, "commit")
	local dv = l and select_and_gd(view, l, l)
	check("case2 opened a DiffView", dv ~= nil, "no DiffView opened")
	if dv then
		check("case2 right is the commit", dv.right.commit == e2, dv.right.commit)
		check("case2 left is its parent", dv.left.commit == git("rev-parse", e2 .. "^"), dv.left.commit)
	end
	close_all()
end

-- Case 3: the root commit has no parent; the range starts from the empty tree.
-- Also: q from the opened view returns to the file history.
do
	local view = open_history()
	vim.wait(20000, function() return not view.panel.updating end, 50)
	local n = #view.panel.entries
	local root = view.panel.entries[n].commit.hash
	local l = line_of(view, n, "commit")
	local dv = l and select_and_gd(view, l, l)
	check("case3 opened a DiffView", dv ~= nil, "no DiffView opened")
	if dv then
		local empty_tree = git("hash-object", "-t", "tree", "/dev/null")
		check("case3 right is the root commit", dv.right.commit == root, dv.right.commit)
		check("case3 left is the empty tree", dv.left.commit == empty_tree, dv.left.commit)

		vim.api.nvim_feedkeys("q", "mx", false)
		local back = vim.wait(20000, function()
			local v = lib.get_current_view()
			return v and v:instanceof(FileHistoryView)
		end, 50)
		check("case3 q returns to the history", back, "no FileHistoryView after q")
	end
	close_all()
end

vim.cmd(#failures == 0 and "qa!" or "cq!")
