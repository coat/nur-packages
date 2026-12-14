{
  lib,
  go,
  buildGoModule,
  buildGo127Module,
  fetchFromGitHub,
}: let
  # go.mod requires go 1.27.0 and buildGoModule builds with GOTOOLCHAIN=local,
  # so an older default `go` (nixos-26.05 has 1.26.10) fails; fall back to
  # buildGo127Module there.
  buildGoModule' =
    if lib.versionOlder go.version "1.27.0"
    then buildGo127Module
    else buildGoModule;
in
  buildGoModule' rec {
    pname = "herdr-auto-title";
    version = "0.26.1";

    meta = with lib; {
      description = "Herdr plugin that automatically generates contextual tab titles";
      homepage = "https://github.com/kryptamine/herdr-auto-title";
      license = licenses.mit;
      platforms = platforms.unix;
    };

    src = fetchFromGitHub {
      owner = "kryptamine";
      repo = "herdr-auto-title";
      rev = "v${version}";
      hash = "sha256-VLmw3rQbGfaz9x+fyM6QvbMV7kCyOE/W1AmGAON3jkI=";
    };

    vendorHash = "sha256-UfIpYaA2eIRl29fhi7ESEoHEsyiXmEZ4MO78T0Q6OCs=";

    subPackages = ["cmd/herdr-auto-title"];

    # Herdr runs `[[startup]]` commands with plugin_root as cwd, so the manifest
    # and binary must live side by side, exactly as `herdr plugin install` lays
    # them out. $out is the plugin_root.
    postInstall = ''
      mv "$out/bin/herdr-auto-title" "$out/herdr-auto-title"
      rmdir "$out/bin"
      cp "$src/herdr-plugin.toml" "$out/herdr-plugin.toml"
    '';

    # Consumed by users/features/herdr.nix to generate herdr's plugins.json.
    passthru.herdrPlugin = {
      id = "herdr.auto-title";
      name = "Auto Title";
    };
  }
