-- noice: the cmdline (`:`, `/`, `?`, input()) as a popup in the middle of the
-- screen with its completion menu under it, messages and vim.notify as toasts
-- (history in :Noice), and LSP hover, signature help and progress in its views.
return {
  {
    "folke/noice.nvim",
    -- Not VeryLazy: the cmdline and messages would be the stock ones until then.
    lazy = false,
    dependencies = { "MunifTanjim/nui.nvim" },
    opts = {
      lsp = {
        -- Markdown in hover and signature help drawn by noice's own renderer.
        override = {
          ["vim.lsp.util.convert_input_to_markdown_lines"] = true,
          ["vim.lsp.util.stylize_markdown"] = true,
        },
      },
      presets = {
        -- A message too long for a toast opens in a split.
        long_message_to_split = true,
        -- `:IncRename` (Space+rn) gets its own title in the popup.
        inc_rename = true,
      },
    },
  },
}
