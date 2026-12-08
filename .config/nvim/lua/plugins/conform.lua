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
        -- prettierd handles the web stack.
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
        -- rumdl, as the work repo formats Markdown. It reads the project's rumdl
        -- config, else ~/.config/rumdl/rumdl.toml, which wraps prose at 80.
        -- `gq`/`gw` in Markdown route through conform (see autocmds.lua), so
        -- reflow uses it and leaves tables whole, unlike the built-in reflow.
        markdown = { "rumdl" },
      },
    },
  },
}
