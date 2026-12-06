require("cyberdream").setup({
	transparent = true, -- terminal background shows through
	italic_comments = true,
	variant = "auto", -- follows 'background' (dark/light)
	overrides = function(_)
		-- Cyberdream's cursorline is too faint against a transparent background.
		local cursorline = vim.o.background == "light" and "#e8e8e8" or "#2a2a2a"
		return {
			CursorLine = { bg = cursorline },
			-- blink's menu/docs/signature borders take the same color as every
			-- other float (hover, diagnostics), not cyberdream's lighter one.
			BlinkCmpMenuBorder = { link = "FloatBorder" },
			BlinkCmpDocBorder = { link = "FloatBorder" },
			BlinkCmpSignatureHelpBorder = { link = "FloatBorder" },
		}
	end,
})

-- Apply it. Errors here mean the plugin did not install.
vim.cmd.colorscheme("cyberdream")

vim.keymap.set("n", "<leader>ut", "<cmd>CyberdreamToggleMode<cr>", { desc = "Toggle dark/light mode" })
