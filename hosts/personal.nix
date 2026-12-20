{ config, pkgs, ... }:

{
  imports = [
    ../base.nix
    ../profiles/desktop.nix
    ../profiles/personal.nix
    ../voice/module.nix
    ../opencode.nix
  ];

  home.shellAliases = {
    hms = "home-manager switch --flake ~/.dotfiles#rossrkk@personal";
  };

  home.username = "rossrkk";
  home.homeDirectory = "/home/rossrkk";
  home.stateVersion = "26.05";
}
