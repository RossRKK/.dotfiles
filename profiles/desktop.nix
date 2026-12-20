{ config, pkgs, ... }:

{
  imports = [
    ./plasma.nix
    ./neovide-config.nix
  ];

  xdg.configFile."ghostty".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.dotfiles/.config/ghostty";

  home.packages = with pkgs; [
    ghostty
    obsidian
    # Neovide's nvim gives each agent its own worktree (util/worktree.lua); terminal nvim stays per branch.
    (symlinkJoin {
      name = "neovide";
      paths = [ neovide ];
      nativeBuildInputs = [ makeWrapper ];
      postBuild = "wrapProgram $out/bin/neovide --set AGENT_WORKTREES 1";
    })
    (callPackage ../0xproto-upright.nix { })
    (callPackage ../symbol-fallback-fonts.nix { })
  ];
}
