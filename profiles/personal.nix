{ config, pkgs, ... }:

{
  programs.git.settings.user.email = "ross@rosskelso.com";

  home.packages = [ pkgs.antigravity-cli ];

  home.sessionVariables = {
    NIXOS_OZONE_WL = "1";
  };

  # Launchers for apps the system flake (chaos.nix) installs on this desktop —
  # pinning them is user-level taste, installing them is the machine's job.
  taskbar.extraLaunchers = [
    "applications:discord.desktop"
    "applications:steam.desktop"
    "applications:beepertexts.desktop"
  ];
}
