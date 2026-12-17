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
    x86_64-linux = "sha256-Or7kcEWgBz5E1YyipiKWaYUFoNQXpxP7ad0q6JMFkGs=";
    aarch64-linux = "sha256-tYluBUrDQqD56A40osS0SIH1kTpmpM/bQAeWZ5gw+N0=";
    x86_64-darwin = "sha256-pWOkqqE/KRhwl3B8iXSiLI9T5rBccSMOPUfPFFrNxO4=";
    aarch64-darwin = "sha256-+0A7me3scchV5TD34RGE0cZB23/ye93MIdBsW5kZZtg=";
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
    version = "0.0.0-snapshot.20261214180310";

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
