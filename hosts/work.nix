{ config, pkgs, ... }:

{
  imports = [
    ../base.nix
    ../profiles/windows-neovide.nix
    ../kache.nix
  ];

  programs.git.settings.user.email = "ross.kelso@oxionics.com";

  # WSL has no systemd user session ssh-agent, so start one per shell if needed.
  programs.fish.interactiveShellInit = ''
    if test -z "$SSH_AUTH_SOCK"
        eval (ssh-agent -c) > /dev/null
    end
  '';

  # nvim's side terminals run in background.slice (util/background.lua): past
  # this, a leaky build there is throttled and reclaimed before nvim swaps.
  xdg.configFile."systemd/user/background.slice.d/memory.conf".text = ''
    [Slice]
    MemoryHigh=75%
  '';

  home.shellAliases = {
    hms = "home-manager switch --flake ~/.dotfiles#rosskelso@work";
  };

  home.packages = with pkgs; [
    # Voice mode for agent chats (config/voice.lua) through WSLg's PulseAudio, which has no
    # echo cancelling, so the mic is muted while it speaks. On the CPU whisper takes ~30 s an
    # utterance; on the Arc GPU, reached through WSL's D3D12 by Mesa's dozen Vulkan driver, ~3 s.
    (callPackage ../voice {
      soundServer = "pulseaudio";
      whisper-cpp = symlinkJoin {
        name = "whisper-cpp-wsl-gpu";
        paths = [ (whisper-cpp.override { vulkanSupport = true; }) ];
        nativeBuildInputs = [ makeWrapper ];
        postBuild = ''
          wrapProgram $out/bin/whisper-server \
            --set VK_ICD_FILENAMES ${mesa}/share/vulkan/icd.d/dzn_icd.x86_64.json \
            --prefix LD_LIBRARY_PATH : /usr/lib/wsl/lib
        '';
      };
    })

    ansible
    poethepoet

    # Infra tooling ("cluster access" set)
    (google-cloud-sdk.withExtraComponents [
      google-cloud-sdk.components.gke-gcloud-auth-plugin
    ])
    kubectl
    k9s
    atmos
    yq-go
    jq

    # Infra tooling ("infra engineering" set)
    opentofu
    sops
    kubernetes-helm
    kustomize
    kubeconform
    # Upstream release builds bake the then-latest k3s into k3d's default
    # image; nixpkgs only does that when k3sVersion is set, otherwise k3d
    # falls back to its hardcoded v1.21.7-k3s1. No v prefix.
    (k3d.override { k3sVersion = "1.33.13-k3s1"; })
    go-task
    step-cli
  ];

  home.username = "rosskelso";
  home.homeDirectory = "/home/rosskelso";
  home.stateVersion = "26.05";
}
