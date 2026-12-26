# Missing Perl package additions for musicbrainz-server.
#
# `final` is the resulting perlPackages scope. Only packages that are absent
# from (or removed in) nixpkgs are defined here; everything else comes from
# the nixpkgs perlPackages set.
{ pkgs }:
final: {
  # Missing from nixpkgs.
  DateTimeFormatDuration = final.buildPerlPackage {
    pname = "DateTime-Format-Duration";
    version = "1.06";
    src = pkgs.fetchurl {
      url = "mirror://cpan/authors/id/E/ET/ETHER/DateTime-Format-Duration-1.06.tar.gz";
      hash = "sha256-V22WKVCrvfMvbyrX7geqJ9/gCSaligV8D7UU9nliedo=";
    };
    buildInputs = [
      final.TestFatal
    ];
    propagatedBuildInputs = [
      final.DateTime
      final.ParamsValidate
    ];
    meta = {
      description = "Format and parse DateTime::Durations";
      homepage = "https://metacpan.org/release/DateTime-Format-Duration";
      license = pkgs.lib.licenses.artistic1;
    };
  };

  # Removed from nixpkgs.
  GnuPG = final.buildPerlPackage {
    pname = "GnuPG";
    version = "0.19";
    src = pkgs.fetchurl {
      url = "mirror://cpan/authors/id/Y/YA/YANICK/GnuPG-0.19.tar.gz";
      hash = "sha256-r1Py0/Yyl+BGZ26uFKdilq/dKRDglyO2sRNwhiK3mJs=";
    };
    # The tests expect a configured GnuPG keyring and gpg in PATH.
    doCheck = false;
    meta = {
      description = "Interface to the GNU Privacy Guard";
      homepage = "https://metacpan.org/release/GnuPG";
      license = pkgs.lib.licenses.gpl2Plus;
    };
  };

  MooseXTypesDateTimeW3C = final.buildPerlPackage {
    pname = "MooseX-Types-DateTime-W3C";
    version = "1.103360";
    src = pkgs.fetchurl {
      url = "mirror://cpan/authors/id/A/AJ/AJGB/MooseX-Types-DateTime-W3C-1.103360.tar.gz";
      hash = "sha256-KvSI2cEqUMaUSEa4RYGkUsq+Tl+14e3MGXJXAVKyUVY=";
    };
    buildInputs = [
      final.TestException
    ];
    propagatedBuildInputs = [
      final.DateTime
      final.DateTimeTimeZone
      final.MooseXTypes
    ];
    meta = {
      description = "W3C DateTime format type constraint";
      homepage = "https://metacpan.org/release/MooseX-Types-DateTime-W3C";
      license = pkgs.lib.licenses.artistic1;
    };
  };

  SentryRaven = final.buildPerlPackage {
    pname = "Sentry-Raven";
    version = "1.14";
    src = pkgs.fetchurl {
      url = "mirror://cpan/authors/id/Q/QR/QRRY/Sentry-Raven-1.14.tar.gz";
      hash = "sha256-JXwnNnY0sD5ze+Ak8Ne6EsJ5pYAfrjR86AOemTXDKj4=";
    };
    propagatedBuildInputs = [
      final.DataDump
      final.DevelStackTrace
      final.FileSlurp
      final.HTTPMessage
      final.JSONXS
      final.LWP
      final.LWPProtocolHttps
      final.Moo
      final.MooXTypesMooseLike
      final.URI
      final.UUIDTiny
    ];
    # The test suite requires additional test-only modules not packaged here.
    doCheck = false;
    meta = {
      description = "Sentry integration for Perl";
      homepage = "https://metacpan.org/release/Sentry-Raven";
      license = pkgs.lib.licenses.mit;
    };
  };

  TextDiff3 = final.buildPerlPackage {
    pname = "Text-Diff3";
    version = "0.10";
    src = pkgs.fetchurl {
      url = "mirror://cpan/authors/id/T/TO/TOCIYUKI/Text-Diff3-0.10.tar.gz";
      hash = "sha256-y8OzF0tlY7SqYnWtnXiX86QRX3bTxre3lRFJKLmLMVY=";
    };
    buildInputs = [
      final.TestBase
    ];
    meta = {
      description = "Three-way merge/diff";
      homepage = "https://metacpan.org/release/Text-Diff3";
      license = pkgs.lib.licenses.artistic1;
    };
  };

  TextUnaccentPurePerl = final.buildPerlPackage {
    pname = "Text-Unaccent-PurePerl";
    version = "0.05";
    src = pkgs.fetchurl {
      url = "mirror://cpan/authors/id/P/PJ/PJACKLAM/Text-Unaccent-PurePerl-0.05.tar.gz";
      hash = "sha256-0i5jcmtBZL3xo9f2EZLTuPqmH05BPEgj291nLboGi/I=";
    };
    meta = {
      description = "Remove accents from characters (pure Perl)";
      homepage = "https://metacpan.org/release/Text-Unaccent-PurePerl";
      license = pkgs.lib.licenses.artistic1;
    };
  };

  UnicodeICUCollator = final.buildPerlPackage {
    pname = "Unicode-ICU-Collator";
    version = "0.005";
    src = pkgs.fetchurl {
      url = "mirror://cpan/authors/id/T/TO/TONYC/Unicode-ICU-Collator-0.005.tar.gz";
      hash = "sha256-+aKTQhdnaJQy1w3CPXhbJSRsYg1O0siZHjSJNhxe/Bw=";
    };
    nativeBuildInputs = [
      pkgs.pkg-config
    ];
    buildInputs = [
      pkgs.icu.dev
      final.ExtUtilsConstant
    ];
    meta = {
      description = "Wrapper around ICU collation services";
      homepage = "https://metacpan.org/release/Unicode-ICU-Collator";
      license = pkgs.lib.licenses.artistic1;
    };
  };

  WWWSitemapXML = final.buildPerlPackage {
    pname = "WWW-Sitemap-XML";
    version = "2.02";
    src = pkgs.fetchurl {
      url = "mirror://cpan/authors/id/A/AJ/AJGB/WWW-Sitemap-XML-2.02.tar.gz";
      hash = "sha256-pAv9WyMsAOV8OwCPvN8T9e+9zd0yP7PEGHkk+ju3/Y8=";
    };
    buildInputs = [
      final.ModuleBuild
      final.TestException
      final.TestNoWarnings
    ];
    propagatedBuildInputs = [
      final.Moose
      final.MooseXTypes
      final.MooseXTypesDateTimeW3C
      final.MooseXTypesURI
      final.XMLLibXML
    ];
    meta = {
      description = "XML Sitemap protocol";
      homepage = "https://metacpan.org/release/WWW-Sitemap-XML";
      license = pkgs.lib.licenses.artistic1;
    };
  };
}
