{
  lib,
  stdenvNoCC,
  fetchurl,
}: let
  # Upstream publishes no source, only binaries on the rolling `snapshot`
  # pre-release. Every upstream build replaces those assets in place, so these
  # hashes break whenever it rebuilds: bump version + hashes from
  #   gh api repos/manusa/ai-beacon/releases --jq '.[].assets[] | .name+" "+.digest'
  # and `ai-beacon version` on the new binary.
  hashes = {
    x86_64-linux = "sha256-ck7epnV0LHe4Qu2NANvhWQn4DvAyUWUDjHanyjvIMB0=";
    aarch64-linux = "sha256-YEQ39CsxDEhJArebGDF4/m+cG4/eg4u28Ld2u1F+Vrs=";
    x86_64-darwin = "sha256-ecHq4B6m9PPHu2NoFF09CtgUJi25cv/ajLkwSkxUUoE=";
    aarch64-darwin = "sha256-kkGPsH+eqTDSnDlrLUhYdpC+694J/aKyf2sNv/7NEbY=";
  };
  platform = stdenvNoCC.hostPlatform;
  goos = platform.parsed.kernel.name;
  goarch =
    if platform.isx86_64
    then "amd64"
    else "arm64";
in
  stdenvNoCC.mkDerivation {
    pname = "ai-beacon";
    version = "0.0.0-snapshot.20261211170309";

    src = fetchurl {
      url = "https://github.com/manusa/ai-beacon/releases/download/snapshot/ai-beacon-${goos}-${goarch}";
      hash = hashes.${platform.system};
    };

    dontUnpack = true;

    # Only a download and a copy, so there is nothing worth caching. ci.nix
    # also skips preferLocalBuild packages, which keeps the scheduled CI run
    # from failing every time upstream replaces the snapshot assets.
    preferLocalBuild = true;

    # Go binaries: static on Linux, only system frameworks on darwin.
    installPhase = ''
      runHook preInstall
      install -Dm755 "$src" "$out/bin/ai-beacon"
      runHook postInstall
    '';

    meta = with lib; {
      description = "Web dashboard for monitoring and orchestrating AI coding agents across devices";
      homepage = "https://github.com/manusa/ai-beacon";
      license = licenses.asl20;
      sourceProvenance = [sourceTypes.binaryNativeCode];
      mainProgram = "ai-beacon";
      platforms = builtins.attrNames hashes;
    };
  }
