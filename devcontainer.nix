# The dev env as an OCI image for dev containers: nvim, the toolchains and
# CLI tools, without the home-manager config files (those link to a checkout).
{ pkgs }:
let
  inherit (pkgs) lib;

  tools = pkgs.buildEnv {
    name = "devenv-tools";
    paths =
      import ./dev-tools.nix pkgs
      ++ (with pkgs; [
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
in
pkgs.dockerTools.buildLayeredImage {
  name = "ghcr.io/rossrkk/devenv";
  contents = [
    tools
    fhsLoader
    pkgs.dockerTools.binSh
    pkgs.dockerTools.usrBinEnv
    pkgs.dockerTools.caCertificates
    pkgs.dockerTools.fakeNss
  ];
  extraCommands = "mkdir -p -m 1777 tmp && mkdir -p root workspace";
  config = {
    Cmd = [ "fish" ];
    WorkingDir = "/workspace";
    Env = [
      "PATH=/bin"
      "HOME=/root"
      "USER=root"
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
