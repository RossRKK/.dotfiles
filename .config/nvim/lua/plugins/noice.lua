return {
  {
    "folke/noice.nvim",
    -- Not VeryLazy: the cmdline and messages would be the stock ones until then.
    lazy = false,
    dependencies = { "MunifTanjim/nui.nvim" },
    opts = {
      lsp = {
        override = {
          ["vim.lsp.util.convert_input_to_markdown_lines"] = true,
          ["vim.lsp.util.stylize_markdown"] = true,
        },
      },
      views = {
        -- Covers insert-mode and cmdline completion; uncapped, a long item description stretches the menu across the screen.
        popupmenu = { size = { max_width = 80 } },
        -- LSP progress and other brief notes: bottom left, clear of the agent panel on the right.
        mini = { align = "message-left", position = { col = 0 } },
      },
      presets = {
        long_message_to_split = true,
        inc_rename = true,
      },
    },
  },
}
