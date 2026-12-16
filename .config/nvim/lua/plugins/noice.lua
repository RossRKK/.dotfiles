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
      presets = {
        long_message_to_split = true,
        inc_rename = true,
      },
    },
  },
}
