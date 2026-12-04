{
  lib,
  stdenv,
  fetchFromGitHub,
  fetchPnpmDeps,
  makeWrapper,
  nodejs_24,
  pnpm_12,
  pnpmConfigHook,
  git,
  go,
  go_1_27,
}: let
  # package.json's engines floor (24.22.3, checked by scripts/check-node.mjs
  # and the CLI) is what nixpkgs' nodejs_24 ships.
  nodejs = nodejs_24;
  # packageManager pins pnpm 12; the lockfiles are v9.
  pnpm = pnpm_12;
  # computerd's go.mod requires go 1.26.11 and the build runs with
  # GOTOOLCHAIN=local, so an older default `go` (nixos-26.05 has 1.26.10)
  # fails; fall back to go_1_27 there.
  goFloor = "1.26.11";
  go' =
    if lib.versionOlder go.version goFloor
    then go_1_27
    else go;
in
  stdenv.mkDerivation (finalAttrs: {
    pname = "agentrun";
    version = "0.1.0-beta.170";

    src = fetchFromGitHub {
      owner = "Parcha-ai";
      repo = "agentrun";
      rev = "v${finalAttrs.version}";
      hash = "sha256-tAb+1jtdCHf9IItJFrn6CXSwPUHFLAZSocuunc6kRAs=";
    };

    # pnpm-workspace.yaml disables every dependency's install script
    # (allowBuilds), as the image's `pnpm install --ignore-scripts` does.
    pnpmDeps = fetchPnpmDeps {
      inherit (finalAttrs) pname version src;
      inherit pnpm;
      fetcherVersion = 5;
      hash = "sha256-tLMOoQgCBkMxEEuyry6eLFEq/N+zsBkzI2z8powfYqE=";
    };

    # The console (apps/console) is its own pnpm project outside the
    # workspace, with its own lockfile, so it needs its own store.
    consoleDeps = fetchPnpmDeps {
      pname = "agentrun-console";
      inherit (finalAttrs) version src;
      inherit pnpm;
      sourceRoot = "${finalAttrs.src.name}/apps/console";
      fetcherVersion = 5;
      hash = "sha256-k8rcaq9KJkcXTAqyJ7azckNWLKhvOtY84jD0zivrsMA=";
    };

    nativeBuildInputs = [nodejs pnpm pnpmConfigHook makeWrapper go'];

    # The image build's order: console first (the server build copies its
    # dist into packages/serve/dist/console), then every workspace. The root
    # `pnpm run build` then finds the console current by its input hash.
    # pnpmConfigHook installed the root workspace; run it again for the
    # console's lockfile.
    buildPhase = ''
      runHook preBuild

      pnpmDeps=${finalAttrs.consoleDeps} pnpmRoot=apps/console pnpmConfigHook
      (cd apps/console && pnpm run build)
      pnpm run build
      test -f packages/serve/dist/console/index.html

      # computerd: the daemon the Docker computer provider copies into each
      # computer (dist/computerd-linux-{amd64,arm64}). Static (CGO_ENABLED=0)
      # and stdlib-only (no go.sum), so it builds offline. Not built: phoned
      # (JDK + Android SDK), which only the phone provider pushes to phones.
      GOTOOLCHAIN=local GOCACHE="$TMPDIR/go-build" GOPATH="$TMPDIR/go" \
        pnpm --filter @parcha/agentrun-computer run build:daemon
      test -x packages/computer/dist/computerd-linux-amd64
      test -x packages/computer/dist/computerd-linux-arm64

      runHook postBuild
    '';

    # The server runs from the workspace tree as built, dev dependencies
    # included: the pi packages it loads are the workspace's devDependencies
    # (upstream: "Never `pnpm prune --prod`"). Like the image, drop the
    # coding-agent CLIs; each harness installs its pinned CLI into
    # <data>/harnesses on first use.
    installPhase = ''
      runHook preInstall

      rm -rf apps \
        node_modules/@anthropic-ai/claude-agent-sdk node_modules/@anthropic-ai/claude-agent-sdk-* \
        node_modules/@anthropic-ai/claude-code node_modules/.bin/claude \
        node_modules/@openai/codex node_modules/@openai/codex-* node_modules/.bin/codex
      sh packages/serve/docker/image-check.sh .

      mkdir -p "$out/lib/agentrun"
      cp -r package.json node_modules packages "$out/lib/agentrun/"

      # The launcher hands secrets to the server over a pipe; it needs a
      # `node` on PATH, and harness installs need `npm` (Node's execPath is
      # nodejs-slim, which has none beside it). git is for agents' learning
      # folders and PR checkouts.
      makeWrapper "$out/lib/agentrun/packages/serve/launcher/agentrun-serve" "$out/bin/agentrun-serve" \
        --prefix PATH : ${lib.makeBinPath [nodejs git]}
      makeWrapper ${lib.getExe' nodejs "node"} "$out/bin/agentrun" \
        --add-flags "$out/lib/agentrun/packages/agentrun/bin/agentrun.mjs" \
        --prefix PATH : ${lib.makeBinPath [nodejs git]}

      runHook postInstall
    '';

    passthru = {inherit nodejs;};

    meta = {
      description = "Control plane, durable execution and learning loop around agent harnesses (Claude Code, Codex, OpenCode, pi)";
      homepage = "https://github.com/Parcha-ai/agentrun";
      license = lib.licenses.asl20;
      mainProgram = "agentrun";
      platforms = lib.platforms.linux ++ lib.platforms.darwin;
    };
  })
