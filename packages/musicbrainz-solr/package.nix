{
  pkgs,
  lib,
  fetchFromGitHub,
  fetchurl,
  maven,
}:

let
  version = "4.1.0";
  mavenVersion = "0.0.1-SNAPSHOT";

  mmdSchemaSrc = fetchFromGitHub {
    owner = "metabrainz";
    repo = "mmd-schema";
    rev = "3be752b2eb0e3a10c79510abc8aa53074caab434";
    hash = "sha256-bqwJvCGzQmQuFaqV/Sq2KLN7cFlKLp4FAO6GVzqCSwM=";
  };

  mbSolrSrc = fetchFromGitHub {
    owner = "metabrainz";
    repo = "mb-solr";
    rev = "6db02dd49339356930772afb36ce46a988e05ad1";
    hash = "sha256-rPzdtyMfMW1swdGLI1X3HcZjiPI2MEinHRTSjab4a/k=";
  };

  # mb-solr 4.1.0 needs Jakarta Activation at runtime; upstream ships it
  # alongside the writer JAR in the Solr distribution.
  activationApi = fetchurl {
    url = "https://repo1.maven.org/maven2/jakarta/activation/jakarta.activation-api/2.1.3/jakarta.activation-api-2.1.3.jar";
    hash = "sha256-AbF21xihaSY+eCkGkfxHmXcYa8xrMzSHMlCE1lhvRic=";
  };
in
maven.buildMavenPackage {
  pname = "musicbrainz-solr";
  inherit version;

  src = mbSolrSrc;
  sourceRoot = "source";
  mvnJdk = pkgs.jdk21_headless;
  mvnHash = "sha256-v2S/PI71TdsfoXnZmY3A1EYlOOmRPuEa6fWPb9Lp8O8=";
  doCheck = false;

  postPatch = ''
    mkdir -p mmd-schema
    cp -a ${mmdSchemaSrc}/. mmd-schema/
    chmod -R u+w mmd-schema
    find mmd-schema/brainz-mmd2-jaxb/src/main/java -type f -exec touch {} +

    # Build mmd2 from source together with mb-solr in one Maven reactor.
    # brainz-mmd2-jaxb is a sibling module in the upstream repository.
    cat > pom.xml <<'EOF'
    <project xmlns="http://maven.apache.org/POM/4.0.0">
      <modelVersion>4.0.0</modelVersion>
      <groupId>org.musicbrainz.search</groupId>
      <artifactId>musicbrainz-solr-build</artifactId>
      <version>1</version>
      <packaging>pom</packaging>
      <modules>
        <module>mmd-schema/brainz-mmd2-jaxb</module>
        <module>mb-solr</module>
      </modules>
    </project>
    EOF
  '';

  installPhase = ''
    runHook preInstall
    install -Dm644 mb-solr/target/mb-solr-${mavenVersion}-jar-with-dependencies.jar \
      "$out/share/java/mb-solr.jar"
    install -Dm644 ${activationApi} "$out/share/java/jakarta.activation-api.jar"
    runHook postInstall
  '';

  meta = {
    description = "MusicBrainz Solr QueryResponseWriter JAR";
    homepage = "https://github.com/metabrainz/mb-solr";
    license = lib.licenses.gpl2Plus;
    platforms = lib.platforms.all;
  };
}
