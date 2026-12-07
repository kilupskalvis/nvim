-- The LSP float (<leader>k hover, diagnostic float) keys should act on: the
-- one the cursor is in, else the one the current buffer opened. Other floats
-- (oil, pickers) don't count. Used by Ctrl-d (plugins/editing.lua) and
-- Ctrl-u (config/keymaps.lua) to scroll it like blink's docs window.
local M = {}

---@return integer|nil
function M.win()
	if vim.w.lsp_floating_bufnr then return vim.api.nvim_get_current_win() end
	local win = vim.b.lsp_floating_preview
	return win and vim.api.nvim_win_is_valid(win) and win or nil
end

--- Scroll the float by `lines` screen rows (negative = up) without moving
--- focus. Ctrl-e/Ctrl-y run inside it, so rows hidden by markdown conceal
--- (code fences) don't count: the view moves by what you see.
---@param lines integer
---@return boolean scrolled false when no float is open
function M.scroll(lines)
	local win = M.win()
	if not win then return false end
	local key = vim.keycode(lines > 0 and "<C-e>" or "<C-y>")
	vim.api.nvim_win_call(win, function() vim.cmd("normal! " .. math.abs(lines) .. key) end)
	return true
end

return M
