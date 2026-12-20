{ config, pkgs, ... }:

{
  imports = [
    ../base.nix
    ../profiles/neovide-config.nix
    ../profiles/ghostty-config.nix
  ];

  programs.git.settings.user.email = "ross@rosskelso.com";

  # This Nix-built fish reports an empty $__fish_sysconfdir, so it never scans
  # /etc/fish/conf.d — the usual place Nix's per-shell PATH setup would live.
  # Source it directly instead. shellInit (not interactiveShellInit) so it
  # also applies to non-interactive/login shells, matching what nix-daemon.sh
  # does for zsh/bash via /etc/zshrc and /etc/bashrc.
  programs.fish.shellInit = ''
    if test -e /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.fish
        source /nix/var/nix/profiles/default/etc/profile.d/nix-daemon.fish
    end
  '';

  home.shellAliases = {
    # Primary rebuild for aether — this host is home-manager only, no nix-darwin.
    hms = "home-manager switch --flake ~/.dotfiles#rossrkk@aether";
    # Neovide.app isn't on PATH, and --fork hands the shell back. File arguments are paths on prometheus.
    neovide-prometheus = "NVIM_SSH_HOST=prometheus /Applications/Neovide.app/Contents/MacOS/neovide --fork --neovim-bin nvim-ssh";
  };

  home.username = "rossrkk";
  home.homeDirectory = "/Users/rossrkk";
  home.stateVersion = "26.05";
}
