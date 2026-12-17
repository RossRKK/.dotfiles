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
        -- noice draws insert-mode completion too (ext_popupmenu takes every
        -- popup menu), sized to its longest line: a slash command's long
        -- description would stretch it across the screen.
        popupmenu = { size = { max_width = 60 } },
      },
      presets = {
        long_message_to_split = true,
        inc_rename = true,
      },
    },
  },
}
