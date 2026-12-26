{
  pkgs,
  lib,
  fetchFromGitHub,
  configFile ? null,
}:

let
  version = "5.0.0";
  python = pkgs.python313;

  pythonPackages = python.pkgs.overrideScope (
    final: _prev: (import ./python-packages.nix { inherit pkgs; }) final
  );
in
pythonPackages.buildPythonApplication {
  pname = "sir";
  inherit version;
  pyproject = true;

  src = fetchFromGitHub {
    owner = "metabrainz";
    repo = "sir";
    rev = "58c7723e6e0b23b768e4e5fb368f31fa54e27ea3";
    hash = "sha256-yx9TTLwSHiUtUSDJrOTWu/RTSCQtK2kHX2hAaW+ZTW8=";
  };

  env.SETUPTOOLS_SCM_PRETEND_VERSION = "5.0.0";

  build-system = with pythonPackages; [
    setuptools
    setuptools-scm
  ];

  dependencies = with pythonPackages; [
    mbdata
    mb-rngpy
    psycopg
    psycopg2
    pysolr
    requests
    sentry-sdk
    sqlalchemy
    sqlalchemy-utils
    urllib3
  ];

  # Upstream tests require PostgreSQL and Solr services.
  doCheck = false;

  pythonImportsCheck = [
    "sir"
    "sir.pending_data.handler"
    "sir.schema"
  ];

  postInstall = ''
    sitePackages="$out/${pythonPackages.python.sitePackages}"
    install -d "$sitePackages/sql"
    cp -a sql/. "$sitePackages/sql/"

    install -m644 ${
      if configFile == null then "config.ini.example" else "${configFile}"
    } "$sitePackages/config.ini"

    install -d "$out/bin"
    cat > "$out/bin/sir" <<EOF
    #!${pythonPackages.python.interpreter}
    from sir.__main__ import main

    main()
    EOF
    chmod +x "$out/bin/sir"
  '';

  meta = {
    description = "MusicBrainz search index rebuilder";
    homepage = "https://github.com/metabrainz/sir";
    license = lib.licenses.mit;
    mainProgram = "sir";
  };
}
