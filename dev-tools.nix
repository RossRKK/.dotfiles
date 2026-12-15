# The dev env's tools, installed by base.nix and baked into devcontainer.nix's image.
pkgs: with pkgs; [
  # Plugins and the .config/nvim Lua built in (nvim-package.nix), so pulled
  # config changes reach nvim only on a switch.
  nvim

  # tmux stays a plain package: programs.tmux always generates its own
  # ~/.config/tmux/tmux.conf, which the symlinked ~/.tmux.conf would shadow.
  tmux

  # Runtimes
  python3
  nodejs_26
  # rustup rather than nixpkgs rustc/cargo so per-project rust-toolchain.toml
  # pins (e.g. liboi's nightly + rust-src) are respected; it also proxies
  # rustfmt/clippy/rust-analyzer, which would collide if installed directly
  rustup

  # CLI tools
  any-nix-shell
  gcx # Grafana Cloud CLI
  gnumake # plugin test suites (fishmonger.nvim etc.) drive nvim via make test
  bats # claude-plugins/{agent-status,session-identity}/tests
  imagemagick
  jq # agent-status hook payloads, worktree-tab's session registry
  rust-petname # claude-plugins/session-identity names sessions with it
  openspec # spec-driven development for AI coding agents (openspec.dev)
  terraform
  cmake
  openssl

  # LSP servers (used by neovim via lspconfig; installed here so Mason doesn't
  # try to download pre-compiled binaries that won't run on NixOS)
  basedpyright
  typescript-language-server
  svelte-language-server
  lua-language-server
  yaml-language-server
  vscode-langservers-extracted # provides jsonls
  terraform-ls
  marksman
  helm-ls
  nixd
  buf # provides buf_ls (`buf lsp serve`) for .proto
  roslyn-ls # provides roslyn_ls (Microsoft.CodeAnalysis.LanguageServer) for C#
  api-linter # Google's AIP linter on .proto, run by nvim-lint (plugins/lint.lua)

  # Debug adapters (nvim-dap; debugpy is not here because the python adapter
  # runs debugpy out of each project's venv, see dap.lua)
  vscode-js-debug # provides js-debug (pwa-node adapter)
  vscode-extensions.vadimcn.vscode-lldb.adapter # provides codelldb (used by rustaceanvim)

  # Formatters and CLI tools (same reason)
  gcc # tree-sitter CLI calls cc to compile parsers
  lld
  llvm
  tree-sitter
  stylua
  prettierd
  (callPackage ./rumdl.nix { }) # Markdown, at the work repo's release
  ruff
  shfmt
  shellcheck
  gdtoolkit_4 # provides gdformat / gdlint
  nixfmt # official nixfmt (RFC 166)
]
