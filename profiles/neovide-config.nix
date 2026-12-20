{ config, ... }:

# Neovide reads ~/.config/neovide/config.toml on Linux and macOS alike.
{
  xdg.configFile."neovide".source =
    config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.dotfiles/.config/neovide";
}
