# Voice mode for agent chats (config/voice.lua). Opt in by importing this module on a host with an
# NVIDIA GPU, which whisper.cpp transcribes on.
{ pkgs, ... }:

{
  home.packages = [
    (pkgs.callPackage ./. {
      whisper-cpp = pkgs.whisper-cpp.override { cudaSupport = true; };
    })
  ];
}
