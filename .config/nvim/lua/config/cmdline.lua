-- Cmdline completion that shows as you type (`:h cmdline-autocompletion`),
-- rather than only on <Tab>. noselect: typing on never takes the first match
-- unasked; <Tab> still picks one.
vim.opt.wildmode = "noselect:lastused,full"
vim.opt.wildoptions = "pum,fuzzy"

vim.api.nvim_create_autocmd("CmdlineChanged", {
  pattern = { ":", "/", "?" },
  callback = function()
    vim.fn.wildtrigger()
  end,
})

-- With the menu always up, <Up>/<Down> would walk it; keep them for history
-- (prefix-filtered, as stock), leaving <Tab>/<S-Tab> and <C-n>/<C-p> for the menu.
for _, key in ipairs({ "<Up>", "<Down>" }) do
  vim.keymap.set("c", key, function()
    return vim.fn.wildmenumode() == 1 and "<C-e>" .. key or key
  end, { expr = true, desc = "Cmdline history" })
end
