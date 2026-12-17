{
  lib,
  stdenv,
  fetchFromGitHub,
  makeWrapper,
  python3,
  libarchive,
  rclone,
  util-linux,
  unar,
  _7zz,
  _7zz-rar,
  igir,
  innoextract,
  withUnfreeRar ? false,
}:
stdenv.mkDerivation rec {
  pname = "romarr";
  version = "1.30.1";

  src = fetchFromGitHub {
    owner = "BlizzHacker";
    repo = "romarr";
    rev = "v${version}";
    hash = "sha256-Qlsr237NlWBwOIOHk/DNTpk+HYlRg2T1j3vZaB+LOk8=";
  };

  nativeBuildInputs = [makeWrapper];

  installPhase = let
    # requests is ROMarr's one hard dependency (stdlib otherwise; playwright,
    # rom_hub, pyseccomp and discord are all optional lazy imports). The
    # buildEnv from `withPackages` symlinks requests and its transitive deps
    # into a single site-packages tree.
    #
    # cryptography is a lazy import too, but romarr/oidc.py refuses
    # RS256/ES256 id_tokens without it (no TLS-channel fallback), so OIDC
    # sign-in with most IdPs needs it; both upstream images install it
    # (locks/oidc-runtime.txt).
    py = python3.withPackages (ps: [ps.requests ps.cryptography]);
  in ''
    runHook preInstall
    mkdir -p "$out/lib"
    cp -r romarr "$out/lib/romarr"

    # Bake the version: romarr/version.py reads romarr/_version.py (exactly
    # what the upstream Dockerfile does) so the update check reports a real
    # number instead of "unknown".
    printf '__version__ = "%s"\n' "${version}" > "$out/lib/romarr/_version.py"

    # bsdtar (libarchive) reads 7z/rar/zip but only one RAR volume at a time.
    # For RAR, romarr/library.py::rar_tools prefers a `7zz` whose `7zz i`
    # lists the Rar2/Rar3/Rar5 codecs, then falls back to `unar` + `lsar`;
    # both read split sets. nixpkgs' plain `_7zz` has only the Rar5 format,
    # not the decoders; `_7zz-rar` (unfree unRAR licence) has them, matching
    # the official 7-Zip build the upstream Dockerfile installs. unar (LGPL)
    # is what upstream's browser image ships.
    #
    # romarr/nested_zip.py and audit_archive.py read ZIP members with codecs
    # bsdtar lacks (Deflate64) through any 7-Zip, `library.seven_zip_path`,
    # RAR support not needed; the browser image ships Debian's RAR-less 7zip
    # for that. So the free variant ships plain `_7zz` next to unar, which
    # rar_tools skips because `7zz i` lists no RAR decoders.
    #
    # Cloud storage (romarr/cloud_rclone.py) runs `rclone` from
    # $ROMARR_RCLONE or PATH, under `setpriv --pdeathsig TERM` (util-linux)
    # when that is on PATH, as the upstream Dockerfile installs both. Mounting
    # also needs `fusermount3`, which only works setuid, so that one comes from
    # the system PATH (/run/wrappers/bin on NixOS).
    #
    # romarr/hub.py::igir_status runs `igir` from PATH (1G1R library
    # verification); both upstream images bundle Igir at the version pinned
    # in docker/igir/package.json (IGIR_VERSION in hub.py).
    #
    # romarr/repack_unpack.py::innoextract_path runs `innoextract` from PATH
    # to unpack Inno Setup PC repacks (`unpack_pc_repacks`); both upstream
    # images install it. Its optional `bwrap` sandbox is in neither image,
    # so that one comes from the system PATH.
    makeWrapper "${py}/bin/python" "$out/bin/romarr" \
      --set PYTHONPATH "$out/lib:${py}/${python3.sitePackages}" \
      --set PYTHONDONTWRITEBYTECODE 1 \
      --prefix PATH : "${lib.makeBinPath ([
        igir
        innoextract
        libarchive
        rclone
        util-linux
        (
          if withUnfreeRar
          then _7zz-rar
          else unar
        )
      ]
      ++ lib.optional (!withUnfreeRar) _7zz)}" \
      --add-flags "-m romarr"
    runHook postInstall
  '';

  meta = with lib; {
    description = "The *arr for games: find, verify and organize your game library";
    homepage = "https://github.com/BlizzHacker/romarr";
    license = licenses.mit;
    mainProgram = "romarr";
    platforms = platforms.linux;
  };
}
