# Python package additions for SIR.
#
# `final` is the resulting Python package set. Only packages that are absent
# from nixpkgs are defined here; everything else comes from nixpkgs.
{ pkgs }:
final: {
  mbdata = final.buildPythonPackage rec {
    pname = "mbdata";
    version = "31.0.1";
    pyproject = true;

    src = pkgs.fetchPypi {
      inherit pname version;
      hash = "sha256-hZ0srNcMdznHREvJjLb1cVbgfBxEmxvaVuinTlFbp3Q=";
    };

    build-system = [
      final.poetry-core
      final.poetry-dynamic-versioning
    ];

    dependencies = [ final.six ];

    optional-dependencies = {
      models = [ final.sqlalchemy ];
      search = [ final.lxml ];
    };

    doCheck = false;

    pythonImportsCheck = [ "mbdata" ];

    meta = {
      description = "MusicBrainz SQLAlchemy Models";
      homepage = "https://github.com/metabrainz/mbdata";
      license = pkgs.lib.licenses.mit;
    };
  };

  mb-rngpy = final.buildPythonPackage rec {
    pname = "mb-rngpy";
    version = "2.20260508.0";
    pyproject = true;

    src = pkgs.fetchPypi {
      pname = "mb_rngpy";
      inherit version;
      hash = "sha256-5wrlMzQe/RMXzR7N0eKCHQGaEO48rgYeCByDZ8X4aLw=";
    };

    env.SETUPTOOLS_SCM_PRETEND_VERSION = version;

    build-system = [
      final.setuptools
      final.setuptools-scm
    ];

    dependencies = [
      final.lxml
      final.six
    ];

    nativeCheckInputs = [ final.pytestCheckHook ];

    pythonImportsCheck = [
      "mbrng"
      "mbrng.models"
    ];

    meta = {
      description = "Python bindings for the MusicBrainz XML Metadata RELAX NG schema";
      homepage = "https://github.com/metabrainz/mb-rngpy";
      license = pkgs.lib.licenses.mit;
    };
  };
}
