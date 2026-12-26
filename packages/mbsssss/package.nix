{
  pkgs,
  lib,
  stdenv,
  fetchFromGitHub,
}:

stdenv.mkDerivation {
  pname = "mbsssss";
  version = "2025-05-18";

  src = fetchFromGitHub {
    owner = "metabrainz";
    repo = "mbsssss";
    rev = "8751dff89b06bea58b57edb3593b91b277db21b8";
    hash = "sha256-A/Nwdg3n2IUu00APMCpPi2KqMr71VE4hbEom2+lvhYc=";
  };

  nativeBuildInputs = [ pkgs.zip ];

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/share/mbsssss"
    cp -a . "$out/share/mbsssss/"
    chmod -R u+rwX "$out/share/mbsssss"

    # Build the per-core configset archives used for SolrCloud config upload.
    for conf_dir in "$out/share/mbsssss"/*/conf; do
      core="''${conf_dir%/conf}"
      core="''${core##*/}"
      (cd "$conf_dir" && zip -qr "$out/share/mbsssss/$core.zip" .)
    done

    runHook postInstall
  '';

  meta = {
    description = "MusicBrainz Simple Solr Search Server Schema";
    homepage = "https://github.com/metabrainz/mbsssss";
    license = lib.licenses.gpl2Plus;
    platforms = lib.platforms.all;
  };
}
