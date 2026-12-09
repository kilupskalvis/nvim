-- mini.diff, used only for its overlay: <leader>go shows the whole buffer as
-- an inline diff against the index (deleted lines in place, changed words
-- highlighted). gitsigns still owns the gutter, hunk keys and staging, so
-- mini.diff draws nothing by default and maps nothing.
require("mini.diff").setup({
	-- 'number' tints line numbers instead of taking a sign column slot; the
	-- groups are cleared below so nothing shows until the overlay is on.
	view = { style = "number" },
	mappings = {
		apply = "",
		reset = "",
		textobject = "",
		goto_first = "",
		goto_prev = "",
		goto_next = "",
		goto_last = "",
	},
})

local function hide_number_tint()
	for _, kind in ipairs({ "Add", "Change", "Delete" }) do
		vim.api.nvim_set_hl(0, "MiniDiffSign" .. kind, {})
	end
end
hide_number_tint()
vim.api.nvim_create_autocmd("ColorScheme", {
	group = vim.api.nvim_create_augroup("MiniDiffHideTint", { clear = true }),
	callback = hide_number_tint,
})

vim.keymap.set("n", "<leader>go", function() require("mini.diff").toggle_overlay(0) end, { desc = "Toggle inline diff overlay" })

local M = {}

-- Diff `buf` against `ref` (file text, "" for none) instead of the index, with
-- the overlay on. The git source would put the index back whenever it
-- changes, so the buffer gets a source that never updates. `ref == nil`
-- keeps the index and only turns the overlay on.
function M.pin(buf, ref)
	if ref then
		MiniDiff.disable(buf)
		vim.b[buf].minidiff_config = { source = MiniDiff.gen_source.none() }
		MiniDiff.enable(buf)
		MiniDiff.set_ref_text(buf, ref)
	end
	if not (MiniDiff.get_buf_data(buf) or {}).overlay then MiniDiff.toggle_overlay(buf) end
end

-- Back to the index with the overlay off.
function M.unpin(buf)
	if not vim.api.nvim_buf_is_valid(buf) then return end
	MiniDiff.disable(buf)
	vim.b[buf].minidiff_config = nil
	MiniDiff.enable(buf)
end

return M
