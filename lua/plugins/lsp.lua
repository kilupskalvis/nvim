-- Native LSP wiring. Server definitions live in lsp/<name>.lua at the config
-- root; Neovim reads them by name when enabled below. Three concerns here:
-- which servers to enable, what happens when one attaches to a buffer, and
-- how diagnostics are displayed.

-- Servers -----------------------------------------------------------------

local servers = {
	"lua_ls",
	"gopls",
	"pyright",
	"ruff",
	"djls",
	"djlsp",
	"rust_analyzer",
	"vtsls",
	"eslint",
	"jsonls",
	"yamlls",
	"html",
	"cssls",
	"tailwindcss",
	"bashls",
	"dockerls",
	"docker_compose_language_service",
	"marksman",
	"taplo",
	"clangd",
}

-- Only enable servers whose binary exists. Mason has prepended its bin/ to
-- PATH by now (plugins.mason loads first). A missing server degrades to
-- "no LSP for that language" and a note in :checkhealth config, instead of
-- an error on every buffer of that filetype.
local missing = {}
for _, name in ipairs(servers) do
	local cfg = vim.lsp.config[name]
	local bin = cfg and type(cfg.cmd) == "table" and cfg.cmd[1]
	if bin and vim.fn.executable(bin) == 0 then
		table.insert(missing, ("%s (%s)"):format(name, bin))
	else
		vim.lsp.enable(name)
	end
end

vim.health = vim.health or {}
-- :checkhealth config
package.preload["config.health"] = function()
	return {
		check = function()
			vim.health.start("LSP servers")
			if #missing == 0 then
				vim.health.ok("all configured servers found on PATH")
			else
				for _, m in ipairs(missing) do
					vim.health.warn("not found: " .. m, "install with :Mason")
				end
			end
		end,
	}
end

-- Attach ------------------------------------------------------------------
-- Runs once per (server, buffer). Neovim already provides defaults:
-- grn rename, gra code action, grr references, gri implementation,
-- grt type definition, gO document symbols, <C-s> signature help (insert).
-- We add the <leader>c family and a few gd-style keys.
vim.api.nvim_create_autocmd("LspAttach", {
	group = vim.api.nvim_create_augroup("config_lsp_attach", { clear = true }),
	callback = function(args)
		local client = assert(vim.lsp.get_client_by_id(args.data.client_id))
		local buf = args.buf
		local function map(lhs, rhs, desc, mode) vim.keymap.set(mode or "n", lhs, rhs, { buffer = buf, desc = desc }) end

		-- Navigation goes through the snacks picker: one result jumps straight
		-- there, several show as a list with preview. The raw vim.lsp.buf
		-- versions fill the quickfix list at the bottom instead.
		local pick = package.loaded["snacks"] and Snacks.picker
		map("gd", pick and pick.lsp_definitions or vim.lsp.buf.definition, "Go to definition")
		map("gD", pick and pick.lsp_declarations or vim.lsp.buf.declaration, "Go to declaration")
		map("gI", pick and pick.lsp_implementations or vim.lsp.buf.implementation, "Go to implementation")
		map("gy", pick and pick.lsp_type_definitions or vim.lsp.buf.type_definition, "Go to type definition")
		map("gr", pick and function() pick.lsp_references() end or vim.lsp.buf.references, "References", { "n" })
		-- inc-rename previews every occurrence while you type the new name.
		-- expr mapping: returns the command line to run, cursor word prefilled.
		if package.loaded["inc_rename"] then
			vim.keymap.set("n", "<leader>cr", function()
				-- IncRename redraws the buffer on every keystroke (inccommand
				-- preview); smear-cursor's animation toward the cmdline loses its
				-- target mid-jump and the trail sticks. Pause it for this cmdline.
				local smear = package.loaded["smear_cursor"]
				if smear and smear.enabled then
					smear.enabled = false
					vim.api.nvim_create_autocmd("CmdlineLeave", {
						once = true,
						callback = function()
							vim.schedule(function() smear.enabled = true end)
						end,
					})
				end
				return ":IncRename " .. vim.fn.expand("<cword>")
			end, { buffer = buf, expr = true, desc = "Rename (preview)" })
		else
			map("<leader>cr", vim.lsp.buf.rename, "Rename")
		end
		map("<leader>ca", vim.lsp.buf.code_action, "Code action", { "n", "x" })
		-- gK, not <leader>cs (Trouble symbols) and not insert <C-s> (save).
		map("gK", vim.lsp.buf.signature_help, "Signature help")
		map("<leader>cl", "<cmd>checkhealth vim.lsp<cr>", "LSP info")
		map("<leader>cR", function()
			-- Restart every client attached to this buffer.
			for _, c in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
				vim.lsp.enable(c.name, false)
				vim.lsp.enable(c.name, true)
			end
		end, "Restart LSP")

		if client:supports_method("textDocument/inlayHint") then
			map("<leader>uh", function()
				local on = vim.lsp.inlay_hint.is_enabled({ bufnr = buf })
				vim.lsp.inlay_hint.enable(not on, { bufnr = buf })
			end, "Toggle inlay hints")
		end

		if client:supports_method("textDocument/codeLens") then
			map("<leader>cc", vim.lsp.codelens.run, "Run code lens")
		end

		-- ruff and pyright both attach to Python. pyright owns hover;
		-- otherwise you get two hover windows.
		if client.name == "ruff" then client.server_capabilities.hoverProvider = false end
	end,
})

-- Float scrollbar -----------------------------------------------------------
-- Neovim's own floats (hover, diagnostic float) have no scrollbar; blink's
-- menu and docs draw one themselves. Every LSP float opens through
-- open_floating_preview, so wrap it and attach blink's scrollbar to the
-- window: same look as completion. Uses blink internals
-- (blink.cmp.lib.window.scrollbar); if a blink update moves them, floats
-- simply open without a bar (tests/hover.lua catches it).
local scrollbars = {} -- float window id -> blink scrollbar
local open_floating_preview = vim.lsp.util.open_floating_preview
---@diagnostic disable-next-line: duplicate-set-field
vim.lsp.util.open_floating_preview = function(...)
	local buf, win = open_floating_preview(...)
	local ok, scrollbar = pcall(require, "blink.cmp.lib.window.scrollbar")
	-- A second <leader>k returns the same window; it already has its bar.
	if not ok or not win or not vim.api.nvim_win_is_valid(win) or scrollbars[win] then return buf, win end

	-- No gutter: with a border, blink draws just the thumb on the right edge.
	local bar = scrollbar.new({ enable_gutter = false })
	scrollbars[win] = bar
	local function update()
		if vim.api.nvim_win_is_valid(win) then bar:update(win) end
	end
	vim.schedule(update) -- once the float has its final size

	local group = vim.api.nvim_create_augroup("config_float_scrollbar_" .. win, { clear = true })
	vim.api.nvim_create_autocmd({ "WinScrolled", "WinResized" }, {
		group = group,
		callback = function()
			if vim.v.event[tostring(win)] then update() end
		end,
	})
	vim.api.nvim_create_autocmd("WinClosed", {
		group = group,
		pattern = tostring(win),
		callback = function()
			scrollbars[win] = nil
			-- Closing windows from inside WinClosed is not allowed; right after.
			vim.schedule(function()
				bar:update()
				pcall(vim.api.nvim_del_augroup_by_id, group)
			end)
		end,
	})
	return buf, win
end

-- Diagnostics --------------------------------------------------------------
vim.diagnostic.config({
	underline = true,
	update_in_insert = false, -- wait until leaving insert mode
	severity_sort = true, -- errors above warnings in signs and lists
	virtual_text = false, -- tiny-inline-diagnostic draws messages instead (below)
	float = { source = "if_many" }, -- border comes from 'winborder'
	signs = {
		text = {
			[vim.diagnostic.severity.ERROR] = " ",
			[vim.diagnostic.severity.WARN] = " ",
			[vim.diagnostic.severity.HINT] = " ",
			[vim.diagnostic.severity.INFO] = " ",
		},
	},
})

-- tiny-inline-diagnostic: the cursor line's diagnostics drawn inline, wrapped
-- to the window width so they stay readable in narrow splits (built-in
-- virtual text is cut off at the window edge). Errors also show on every
-- other line, on one row (may be cut off); warnings and hints only on the
-- cursor line. ]d / <leader>cd still open the float.
require("tiny-inline-diagnostic").setup({
	options = {
		show_source = { enabled = true, if_many = true }, -- which server, when more than one reports
		multilines = { enabled = true, always_show = true, severity = { vim.diagnostic.severity.ERROR } },
		override_open_float = true, -- hide the inline text while the float is open
	},
})

-- lazydev: when editing this config, lua_ls gets Neovim's runtime files and
-- the plugin directory as library, so vim.* and plugin APIs resolve.
require("lazydev").setup({
	library = {
		{ path = "${3rd}/luv/library", words = { "vim%.uv" } },
	},
})
