{
  lib,
  stdenvNoCC,
  fetchFromGitHub,
  makeWrapper,
  nodejs,
  git,
  sprite,
  flyctl,
  # The Sprite CLI is unfree. Without it, the plugin uses the `sprite` on the
  # user's PATH (or `spriteBin` in the plugin's config.json).
  withSprite ? false,
  # flyctl backs `"cli": "fly"` in config.json; otherwise `fly` comes from
  # the user's PATH.
  withFlyctl ? false,
}:
stdenvNoCC.mkDerivation (finalAttrs: {
  pname = "herdr-sprites";
  # No tags upstream; version is the manifest's, pinned to a commit.
  version = "0.1.0-unstable-2026-10-28";

  src = fetchFromGitHub {
    owner = "superfly";
    repo = "herdr-sprites-plugin";
    rev = "68956f20a7ddacdb3014bd9e35803578ed9d4e5c";
    hash = "sha256-REp+2ja8XPPjrX5vX6EaDs3B88heTj9ebOFCGU0VwGE=";
  };

  # `"cli": "fly"`, which also works with Sprites 2 organizations, and
  # `image`/`init`/`imageAuthFromDocker` for custom container images.
  patches = [./fly-backend.patch];

  nativeBuildInputs = [makeWrapper];
  nativeCheckInputs = [nodejs git];

  dontBuild = true;

  doCheck = true;
  checkPhase = ''
    runHook preCheck
    # The tests write stub CLIs with this shebang; the sandbox has no /usr/bin/env.
    substituteInPlace test/*.test.mjs \
      --replace-quiet '#!/usr/bin/env node' '#!${lib.getExe nodejs}'
    HOME=$TMPDIR node --test test/*.test.mjs
    runHook postCheck
  '';

  # Plain node scripts, no npm dependencies. $out is the plugin_root.
  #
  # Every local node process goes through one wrapper: the manifest's actions
  # and pane run it directly, and the bridge (which the action types into a
  # pane shell, so it does not inherit the action's environment) is launched
  # through it in place of process.execPath. The wrapper appends git (and
  # optionally sprite and flyctl) to PATH, so the user's own copies still win
  # and the default `spriteBin` (`sprite` or `fly`) that gets saved in
  # per-pane state never names a store path.
  #
  # The `node` calls in src/auth.mjs and src/core.mjs run on the remote
  # Sprite with the image's node, and src/workspace.mjs and
  # src/agent-runner.mjs are uploaded there; those are left alone.
  installPhase = ''
    runHook preInstall

    mkdir -p "$out"
    cp -r src package.json LICENSE "$out/"

    makeWrapper ${lib.getExe nodejs} "$out/libexec/node" \
      --suffix PATH : ${lib.makeBinPath ([git] ++ lib.optional withSprite sprite ++ lib.optional withFlyctl flyctl)}

    substitute herdr-plugin.toml "$out/herdr-plugin.toml" \
      --replace-fail '["node", ' "[\"$out/libexec/node\", "
    substituteInPlace "$out/src/core.mjs" \
      --replace-fail '[process.execPath, ' "['$out/libexec/node', "

    runHook postInstall
  '';

  passthru.herdrPlugin = {
    id = "sprites";
    name = "Sprites";
  };

  meta = {
    description = "Herdr plugin: run coding agents in persistent Sprites with worktree transfer and checkpoint rollback";
    homepage = "https://github.com/superfly/herdr-sprites-plugin";
    license = lib.licenses.mit;
    platforms = lib.platforms.linux ++ lib.platforms.darwin;
  };
})
