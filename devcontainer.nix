# The dev env as an OCI image for dev containers: nvim, claude, the toolchains
# and CLI tools, without the home-manager config files (those link to a checkout).
# Private only: it carries unfree and non-redistributable packages.
{ pkgs }:
let
  inherit (pkgs) lib;

  # Mods from the store: the image has no checkout to load them from.
  claude = pkgs.callPackage ./claude-code.nix { pluginRoot = ./claude-plugins; };

  tools = pkgs.buildEnv {
    name = "devenv-tools";
    paths =
      import ./dev-tools.nix pkgs
      ++ (with pkgs; [
        claude
        # agentic.nvim's Claude Code chat (plugins/agentic.lua), over ACP.
        (callPackage ./claude-agent-acp.nix { inherit claude; })

        # What base.nix's programs.* modules install.
        fish
        git
        git-lfs
        gh
        lazygit
        ripgrep
        fd
        fzf
        zoxide
        starship
        htop
        btop
        uv

        # A NixOS system provides these; an image starts empty.
        bashInteractive
        coreutils
        findutils
        diffutils
        gnugrep
        gnused
        gawk
        gnutar
        gzip
        less
        which
        procps
        curl
        openssh
      ]);
  };

  # rustup toolchains and uv's managed pythons are generic Linux binaries, so they
  # need an FHS loader; nix-ld is one, as programs.nix-ld provides on NixOS.
  fhsLoader = pkgs.runCommand "nix-ld-loader" { } ''
    mkdir -p $out/lib64
    ln -s ${pkgs.nix-ld}/libexec/nix-ld $out/lib64/$(basename ${pkgs.stdenv.cc.bintools.dynamicLinker})
  '';

  # Non-root with a numeric UID, as Pod Security "restricted" requires.
  user = {
    name = "dev";
    uid = 1000;
    home = "/home/dev";
  };
in
pkgs.dockerTools.buildLayeredImage {
  name = "devenv";
  contents = [
    tools
    fhsLoader
    pkgs.dockerTools.binSh
    pkgs.dockerTools.usrBinEnv
    pkgs.dockerTools.caCertificates
    (pkgs.dockerTools.fakeNss.override {
      extraPasswdLines = [
        "${user.name}:x:${toString user.uid}:${toString user.uid}::${user.home}:/bin/fish"
      ];
      extraGroupLines = [ "${user.name}:x:${toString user.uid}:" ];
    })
  ];
  fakeRootCommands = ''
    mkdir -p -m 1777 tmp
    mkdir -p .${user.home} workspace
    chown ${toString user.uid}:${toString user.uid} .${user.home} workspace
  '';
  config = {
    User = "${toString user.uid}:${toString user.uid}";
    Cmd = [ "fish" ];
    WorkingDir = "/workspace";
    Env = [
      "PATH=/bin"
      "HOME=${user.home}"
      "USER=${user.name}"
      "LANG=C.UTF-8"
      "EDITOR=nvim"
      "SSL_CERT_FILE=/etc/ssl/certs/ca-bundle.crt"
      "NIX_LD=${pkgs.stdenv.cc.bintools.dynamicLinker}"
      "NIX_LD_LIBRARY_PATH=${
        lib.makeLibraryPath [
          pkgs.stdenv.cc.cc.lib
          pkgs.zlib
          pkgs.openssl
        ]
      }"
    ];
    Labels."org.opencontainers.image.source" = "https://github.com/RossRKK/.dotfiles";
  };
}
