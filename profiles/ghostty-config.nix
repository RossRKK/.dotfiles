{ config, pkgs, ... }:

{
  xdg.configFile."ghostty".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.dotfiles/.config/ghostty";

  # What differs per OS, which the shared config includes. Outside the linked
  # directory, so home-manager never writes into the repo.
  xdg.configFile."ghostty-platform".text =
    if pkgs.stdenv.hostPlatform.isDarwin then ''
      # Left Option sends Alt to the shell and nvim; right Option still types ∫, é, etc.
      macos-option-as-alt = left
    '' else ''
      # The graphical session exports a stale SHELL=/bin/bash (from before `chsh`
      # to fish), which Ghostty would otherwise inherit. macOS apps get no nix on
      # PATH, so there Ghostty runs the login shell, already fish.
      command = /usr/bin/env fish -l
    '';
}
