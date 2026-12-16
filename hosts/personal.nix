{ config, pkgs, ... }:

{
  imports = [
    ../base.nix
    ../profiles/desktop.nix
    ../profiles/personal.nix
  ];

  home.shellAliases = {
    hms = "home-manager switch --flake ~/.dotfiles#rossrkk@personal";
  };

  # Voice mode for agent chats (config/voice.lua), transcribing on this desktop's NVIDIA GPU.
  home.packages = [
    (pkgs.callPackage ../voice {
      whisper-cpp = pkgs.whisper-cpp.override { cudaSupport = true; };
    })
  ];

  home.username = "rossrkk";
  home.homeDirectory = "/home/rossrkk";
  home.stateVersion = "26.05";
}
