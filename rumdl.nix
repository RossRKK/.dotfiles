# The Markdown formatter at the release the work repo pins in pre-commit:
# nixpkgs' 0.2.x reflows some of its pages differently. Upstream's release
# binaries, as 0.3.x needs rustc 1.98, newer than this flake's nixpkgs has.
{
  lib,
  stdenvNoCC,
  fetchurl,
}:

let
  version = "0.3.8";
  # nix system -> upstream's target triple and the tarball's hash.
  tarballs_by_system = {
    x86_64-linux = {
      target = "x86_64-unknown-linux-musl";
      hash = "sha256-riesZPa7rN5z+I6fAP4/FqJkI+zQ3t6LaihNvILzt2w=";
    };
    aarch64-linux = {
      target = "aarch64-unknown-linux-musl";
      hash = "sha256-hioeEQDtqq7sUo3CBYrX/8z3EQTzUY0DszmBn1//MwQ=";
    };
    aarch64-darwin = {
      target = "aarch64-apple-darwin";
      hash = "sha256-XTr5muS2X29KcyyK4xwxjX1U3vb/ZdM/eOOKcN7ywTk=";
    };
    x86_64-darwin = {
      target = "x86_64-apple-darwin";
      hash = "sha256-RaqSebYgmBMiTEkq/WaH051YFFz2Sd2GXEFbXPY/x6s=";
    };
  };
  host_tarball = tarballs_by_system.${stdenvNoCC.hostPlatform.system};
in
stdenvNoCC.mkDerivation {
  pname = "rumdl";
  inherit version;
  src = fetchurl {
    url = "https://github.com/rvben/rumdl/releases/download/v${version}/rumdl-v${version}-${host_tarball.target}.tar.gz";
    inherit (host_tarball) hash;
  };
  sourceRoot = ".";
  installPhase = ''
    install -Dm755 rumdl $out/bin/rumdl
  '';
  doInstallCheck = true;
  installCheckPhase = ''
    $out/bin/rumdl --version | grep -F ${version}
  '';
  meta = {
    description = "Markdown linter and formatter";
    homepage = "https://github.com/rvben/rumdl";
    license = lib.licenses.mit;
    mainProgram = "rumdl";
    platforms = lib.attrNames tarballs_by_system;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
  };
}
