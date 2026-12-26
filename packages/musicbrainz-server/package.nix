{
  pkgs,
  lib,
  stdenv,
  fetchFromGitHub,
  replaceVars,
  dbDefs ? null,
}:

let
  version = "2026-12-03.0";
  tag = "v-${version}";

  nodejs = pkgs.nodejs_24;
  yarn-berry = pkgs.yarn-berry_4.override { inherit nodejs; };

  # Upstream pins Yarn 4.13.0 and lockfile version 8; nixpkgs provides Yarn
  # 4.19 (lockfile version 10). This patch mirrors the lockfile migration
  # Yarn 4.19 performs, following nixpkgs's affine package.
  yarnLockPatch = replaceVars ./yarn-lock.patch {
    YARN_LOCKFILE_VERSION_PLACEHOLDER = yarn-berry.lockfileVersion;
  };

  src = fetchFromGitHub {
    owner = "metabrainz";
    repo = "musicbrainz-server";
    inherit tag;
    hash = "sha256-KXcribNRBK8XVWfx0ZE9/PeMFIomp/i/PkR3mBCDjmQ=";
  };

  offlineCache = yarn-berry.fetchYarnBerryDeps {
    inherit src;
    patches = [ yarnLockPatch ];
    hash = "sha256-bNQnLHGJ7/nAcO8hPo9H4m6z/2NtvUY2+m/eN28G4Gc=";
  };

  # Add missing CPAN packages from perl-packages.nix to the nixpkgs Perl
  # package set before creating the application's environment.
  perlPackages = pkgs.perlPackages.overrideScope (
    final: _prev: (import ./perl-packages.nix { inherit pkgs; }) final
  );

  perlEnv = pkgs.perl.buildEnv.override {
    extraLibs = with perlPackages; [
      # cpanfile runtime dependencies
      AlgorithmDiff
      aliased
      AuthenPassphrase
      CatalystActionRenderView
      CatalystAuthenticationCredentialHTTP
      CatalystPluginAuthentication
      CatalystPluginCache
      CatalystPluginCacheHTTP
      CatalystPluginSessionStateCookie
      CatalystRuntime
      CatalystViewTT
      CatalystXRoleApplicator
      CGIExpand
      CGISimple
      ClassLoad
      Clone
      CryptURandom
      DataCompare
      DataDumperConcise
      DataOptList
      DataPage
      DataUUIDMT
      DateCalc
      DateTime
      DateTimeFormatDuration
      DateTimeFormatISO8601
      DateTimeFormatNatural
      DateTimeFormatPg
      DateTimeLocale
      DateTimeTimeZone
      DBDPg
      DBI
      DBIxConnector
      DigestHMAC
      DigestMD5File
      EmailAddressXS
      EmailMIME
      EmailSender
      EmailValid
      EncodeDetect
      ExceptionClass
      FileSlurp
      GnuPG
      HashMerge
      HTMLFormHandler
      HTMLTiny
      HTMLTreeBuilderXPath
      HTTPDate
      IOString
      JSON
      JSONXS
      ListAllUtils
      ListUtilsBy
      libintl-perl
      LogDispatch
      LWPProtocolHttps
      MethodSignaturesSimple
      ModulePluggable
      Moose
      MooseXClone
      MooseXGetopt
      MooseXMethodAttributes
      MooseXRoleParameterized
      MooseXRunnable
      MooseXSingleton
      MooseXTypes
      MooseXTypesStructured
      MooseXTypesURI
      MROCompat
      Plack
      PlackMiddlewareDebug
      Readonly
      Redis
      RESTUtils
      SetScalar
      StatisticsBasic
      StringCamelCase
      StringCompareConstantTime
      StringShellQuote
      StringTT
      TemplatePluginClass
      TemplatePluginJavaScript
      TemplatePluginJSONEscape
      TemplateToolkit
      TextDiff3
      TextMarkdown
      TextTrim
      TextUnaccentPurePerl
      TextWikiFormat
      Throwable
      UnicodeICUCollator
      URI
      XMLLibXML
      XMLParserLite
      RSSParserLite
      XMLSimple
      XMLXPath

      # cpanfile production feature
      DateTimeFormatW3CDTF
      ParallelForkManager
      SentryRaven
      ServerStarter
      Starlet
      WWWSitemapXML
    ];
  };

  runtimePath = lib.makeBinPath [
    perlEnv
    nodejs
    pkgs.bash
    pkgs.coreutils
    pkgs.gnupg
  ];
in
stdenv.mkDerivation {
  pname = "musicbrainz-server";
  inherit version src;
  patches = [
    yarnLockPatch
    ./coverage-runtime.patch
  ];
  inherit offlineCache;

  nativeBuildInputs = [
    nodejs
    yarn-berry
    (yarn-berry.yarnBerryConfigHook.override { inherit nodejs; })
    perlEnv
    pkgs.bash
    pkgs.gettext
  ];

  env = {
    NODE_ENV = "production";
    BROWSER_TARGET = "production";
    GIT_BRANCH = tag;
    GIT_SHA = tag;
    # shellcheck disable=SC2034
    GIT_MSG = "MusicBrainz Server ${tag}";
    NO_CACHE = "1";
    NODE_OPTIONS = "--max-old-space-size=4096";
  };

  postPatch = ''
    patchShebangs script admin bin

    # Use the supplied DBDefs.pm when provided; otherwise build and package
    # with the included sample preferences.
    install -m644 ${if dbDefs == null then "lib/DBDefs.pm.sample" else "${dbDefs}"} lib/DBDefs.pm
  '';

  buildPhase = ''
    runHook preBuild

    NO_YARN=1 ./script/compile_resources.sh

    # compile_resources.sh backgrounds webpack and `wait` does not propagate
    # individual job failures, so check for the expected outputs explicitly.
    test -f root/static/build/server.js
    test -f root/static/build/rev-manifest.json

    make -C po -j$NIX_BUILD_CORES \
      GIT_LS_PERL=true GIT_LS_JS=true GIT_LS_TT=true \
      GIT_LS_STATTT=true GIT_LS_STATJS=true deploy

    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall

    # Keep only production Node.js dependencies in the final output.
    export HOME=$(mktemp -d)
    export YARN_ENABLE_NETWORK=0
    export YARN_ENABLE_TELEMETRY=0
    export YARN_ENABLE_GLOBAL_CACHE=0
    export YARN_ENABLE_IMMUTABLE_INSTALLS=1
    yarn workspaces focus --production --all
    rm -rf node_modules/.cache

    appRoot="$out/share/musicbrainz-server"
    mkdir -p "$appRoot" "$out/bin"

    cp -a \
      admin \
      app.psgi \
      bin \
      contrib \
      entities.json \
      entities.mjs \
      lib \
      node_modules \
      package.json \
      po \
      root \
      script \
      upgrade.json \
      upgrade.sh \
      musicbrainz.yml \
      "$appRoot/"

    # Webpack and dbdefs_to_js.pl embed the build-time source path. Rewrite
    # generated server-side assets to the installation path so the Node
    # renderer can read templates, translations, and the asset manifest.
    if [ "$PWD" != "$appRoot" ]; then
      for asset in \
        root/static/build/server.js \
        root/static/scripts/common/DBDefs.mjs \
        root/static/scripts/common/DBDefs-client.mjs \
        root/static/scripts/common/DBDefs-client-browser.mjs \
        root/types/global_js_dbdefs.js
      do
        if [ -f "$appRoot/$asset" ]; then
          chmod u+w "$appRoot/$asset"
          substituteInPlace "$appRoot/$asset" \
            --replace "$PWD" "$appRoot"
        fi
      done
    fi

    cat > "$out/bin/musicbrainz-server" <<'EOF'
    #!${pkgs.runtimeShell}
    set -e

    APP_ROOT="@APP_ROOT@"
    export PATH="${runtimePath}:$PATH"

    cd "$APP_ROOT"
    exec ${perlEnv}/bin/plackup \
      -Ilib \
      --server Starlet \
      --env deployment \
      --max-workers "''${STARLET_MAX_WORKERS:-10}" \
      --min-reqs-per-child 30 \
      --max-reqs-per-child 90 \
      "$@" \
      app.psgi
    EOF

    substituteInPlace "$out/bin/musicbrainz-server" \
      --replace-fail "@APP_ROOT@" "$appRoot"
    chmod +x "$out/bin/musicbrainz-server"

    runHook postInstall
  '';

  passthru = {
    inherit perlEnv offlineCache;
    updateScript = pkgs.nix-update-script { };
  };

  meta = {
    description = "MusicBrainz Server (website, API and database tools)";
    homepage = "https://github.com/metabrainz/musicbrainz-server";
    license = lib.licenses.gpl2Plus;
    platforms = lib.platforms.linux;
    mainProgram = "musicbrainz-server";
  };
}
