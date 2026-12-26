{
  pkgs,
  lib,
  stdenv,
  fetchurl,
  extraJars ? [ ],
}:

let
  version = "9.7.0";

  java = pkgs.jre_headless;
  gradle =
    (pkgs.gradle-packages.mkGradle {
      version = "8.4";
      hash = "sha256-PhrzrohpIMOsh/epH4FsDHxDbydqbu/bPaFSEA/vcq4=";
      defaultJava = pkgs.jdk17_headless;
    }).wrapped;

  runtimeTools = lib.makeBinPath [
    java
    pkgs.curl
    pkgs.coreutils
    pkgs.findutils
    pkgs.gawk
    pkgs.gnugrep
    pkgs.gnused
    pkgs.lsof
    pkgs.procps
    pkgs.unzip
    pkgs.which
    pkgs.zip
  ];
in
stdenv.mkDerivation (finalAttrs: {
  pname = "solr";
  inherit version;

  src = fetchurl {
    url = "https://archive.apache.org/dist/solr/solr/${version}/solr-${version}-src.tgz";
    hash = "sha256-wpb86sbizbFNLlPCdw8Vmm/6k5KoYmUX8sGGqahSxQY=";
  };

  sourceRoot = "solr-${version}";

  # The generated admin-UI JavaScript client needs additional Node/npm
  # downloads outside Gradle's dependency cache. The server and APIs are
  # built entirely from source without it.
  patches = [ ./webapp-no-js-client.patch ];

  nativeBuildInputs = [
    gradle
    pkgs.jdk17_headless
    pkgs.perl
    pkgs.which
  ];

  mitmCache = gradle.fetchDeps {
    pkg = finalAttrs.finalPackage;
    data = ./deps.json;
  };

  gradleFlags = [
    "-Pversion.release=${version}"
    "--no-scan"
  ];
  gradleBuildTask = ":solr:packaging:installFullDist";
  gradleUpdateTask = ":solr:packaging:installFullDist";

  postPatch = ''
    sed \
      -e 's/@MAX_WORKERS@/4/g' \
      -e 's/@TEST_JVMS@/2/g' \
      gradle/template.gradle.properties > gradle.properties
  '';

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/share/solr" "$out/bin"
    cp -a "solr/packaging/build/solr-${version}/." "$out/share/solr/"
    ${lib.optionalString (extraJars != [ ]) ''
      for jar in ${lib.concatMapStringsSep " " (jar: "\"${jar}\"") extraJars}; do
        install -m644 "$jar" "$out/share/solr/server/lib/ext/"
      done
    ''}

    if grep -q 'compgen -v' "$out/share/solr/bin/solr"; then
      substituteInPlace "$out/share/solr/bin/solr" \
        --replace-fail 'for var in $(compgen -v); do' \
        'for var in ''${!SOLR_@} ''${!ZK_@} ''${!GCS_@} ''${!S3_@} ''${!OTEL_@} ''${!AWS_@}; do'
    fi

    patchShebangs "$out/share/solr/bin"

    cat > "$out/bin/solr" <<EOF
    #!${pkgs.runtimeShell}
    set -eu

    export JAVA_HOME="\''${JAVA_HOME:-${java}}"
    export PATH="${runtimeTools}:\''${PATH:-}"

    exec "$out/share/solr/bin/solr" "\$@"
    EOF
    chmod +x "$out/bin/solr"

    runHook postInstall
  '';

  meta = {
    description = "Apache Solr search platform";
    homepage = "https://solr.apache.org";
    changelog = "https://github.com/apache/solr/blob/releases/solr/${version}/CHANGES.txt";
    license = lib.licenses.asl20;
    mainProgram = "solr";
    platforms = lib.platforms.unix;
    sourceProvenance = with lib.sourceTypes; [
      fromSource
      binaryBytecode
    ];
  };
})
