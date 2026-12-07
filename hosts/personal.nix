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

  # Voice mode for agent chats (config/voice.lua), transcribing on this desktop's NVIDIA GPU,
  # recording from the echo-cancelled mic so talking over its voice hushes it.
  home.packages = [
    (pkgs.callPackage ../voice {
      whisper-cpp = pkgs.whisper-cpp.override { cudaSupport = true; };
      echoCancelledSource = "echo-cancel-source";
    })
  ];

  # The default mic with whatever the default speakers play taken back out of it (WebRTC's AEC).
  # Other programs keep the raw mic unless pointed at this source.
  xdg.configFile."pipewire/pipewire.conf.d/60-echo-cancel.conf".text = ''
    context.modules = [
      { name = libpipewire-module-echo-cancel
        args = {
          library.name = aec/libspa-aec-webrtc
          monitor.mode = true
          capture.props = { node.name = "echo-cancel-capture" node.passive = true }
          source.props = { node.name = "echo-cancel-source" node.description = "Echo-cancelled microphone" }
        }
      }
    ]
  '';

  home.username = "rossrkk";
  home.homeDirectory = "/home/rossrkk";
  home.stateVersion = "26.05";
}
