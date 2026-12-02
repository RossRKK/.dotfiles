return {
  {
    "stevearc/conform.nvim",
    cmd = { "ConformInfo" },
    -- Formatting is manual only. In visual mode conform formats just the
    -- selection, so this composes like an operator on a range.
    keys = {
      {
        "<leader>cf",
        function()
          require("conform").format({ timeout_ms = 1000, lsp_format = "fallback" })
        end,
        mode = { "n", "v" },
        desc = "Format buffer (or selection)",
      },
    },
    opts = {
      -- Prettier's CLI flags override a project config, which prettierd can't
      -- take, so prose wraps at textwidth even where the project leaves it alone.
      formatters = {
        markdown_prose = {
          inherit = "prettier",
          prepend_args = { "--prose-wrap", "always", "--print-width", "80" },
        },
      },
      -- No format_on_save: formatting is manual, via <leader>cf (see keys).
      -- Formatter CLIs are installed via Nix (home-manager base.nix), except
      -- rustfmt (rust toolchain) and terraform (terraform CLI), expected
      -- on PATH. Any filetype not listed falls back to the LSP formatter.
      formatters_by_ft = {
        lua = { "stylua" },
        rust = { "rustfmt" },
        python = { "ruff_organize_imports", "ruff_format" },
        terraform = { "terraform_fmt" },
        tf = { "terraform_fmt" },
        sh = { "shfmt" },
        bash = { "shfmt" },
        gdscript = { "gdformat" },
        nix = { "nixfmt" },
        proto = { "buf" },
        -- prettierd handles the web stack and Markdown. `gq`/`gw` in Markdown
        -- route through conform (see autocmds.lua) so reflow uses prettier, which
        -- reflows prose and keeps tables aligned instead of the built-in reflow.
        javascript = { "prettierd" },
        javascriptreact = { "prettierd" },
        typescript = { "prettierd" },
        typescriptreact = { "prettierd" },
        svelte = { "prettierd" },
        json = { "prettierd" },
        jsonc = { "prettierd" },
        yaml = { "prettierd" },
        css = { "prettierd" },
        scss = { "prettierd" },
        html = { "prettierd" },
        markdown = { "markdown_prose" },
      },
    },
  },
}
