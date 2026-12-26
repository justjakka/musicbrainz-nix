{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.services.musicbrainz-server;
  inherit (lib)
    mkDefault
    mkEnableOption
    mkForce
    mkIf
    mkOption
    optional
    types
    ;

  perlString = value: "'" + lib.replaceStrings [ "\\" "'" ] [ "\\\\" "\\'" ] value + "'";

  makeScript =
    name: runtimeInputs: text:
    pkgs.writeTextFile {
      name = name;
      destination = "/bin/${name}";
      executable = true;
      text = ''
        #!${pkgs.runtimeShell}
        set -euo pipefail
        export PATH="${lib.makeBinPath runtimeInputs}:''${PATH:-}"
        ${text}
      '';
    };

  solrHome = "/var/lib/musicbrainz-solr";
  solrLogs = "/var/log/musicbrainz-solr";
  solrRun = "/run/musicbrainz-solr";

  dbDefsFile =
    if cfg.dbDefs != null then
      cfg.dbDefs
    else
      pkgs.writeText "DBDefs.pm" ''
        package DBDefs;
        use strict;
        use warnings;
        use parent 'DBDefs::Default';
        use MusicBrainz::Server::Replication qw( :replication_type );
        use MusicBrainz::Server::DatabaseConnectionFactory;

        MusicBrainz::Server::DatabaseConnectionFactory->register_databases(
            READWRITE => {
                database => ${perlString cfg.postgresql.name},
                host => ${perlString cfg.postgresql.host},
                password => ${perlString cfg.postgresql.password},
                port => ${toString cfg.postgresql.port},
                username => ${perlString cfg.postgresql.user},
            },
            READONLY => {
                database => ${perlString cfg.postgresql.name},
                host => ${perlString cfg.postgresql.host},
                password => ${perlString cfg.postgresql.password},
                port => ${toString cfg.postgresql.port},
                username => ${perlString cfg.postgresql.user},
                read_only => 1,
            },
            TEST => {
                database => ${perlString cfg.postgresql.name},
                host => ${perlString cfg.postgresql.host},
                password => ${perlString cfg.postgresql.password},
                port => ${toString cfg.postgresql.port},
                username => ${perlString cfg.postgresql.user},
            },
            SYSTEM => {
                database => 'postgres',
                host => ${perlString cfg.postgresql.host},
                password => ${perlString cfg.postgresql.superuserPassword},
                port => ${toString cfg.postgresql.port},
                username => ${perlString cfg.postgresql.superuser},
            },
        );

        sub WEB_SERVER { ${perlString cfg.webServer} }
        sub SEARCH_SERVER {
            ${perlString "${cfg.solr.host}:${toString cfg.solr.port}/solr"}
        }
        sub SEARCH_SCHEME { 'http' }
        sub DB_SCHEMA_SEQUENCE { 31 }
        sub DB_STAGING_SERVER { 0 }
        sub DEVELOPMENT_SERVER { 0 }
        sub CATALYST_DEBUG { 0 }
        sub FORK_RENDERER { 1 }
        sub REPLICATION_TYPE { RT_STANDALONE }

        1;
      '';

  solrPackage = pkgs.callPackage ../packages/solr/package.nix {
    extraJars = [
      "${musicbrainzSolrPackage}/share/java/jakarta.activation-api.jar"
    ];
  };
  mbsssssPackage = pkgs.callPackage ../packages/mbsssss/package.nix { };
  musicbrainzSolrPackage = pkgs.callPackage ../packages/musicbrainz-solr/package.nix { };
  musicbrainzServerPackage = pkgs.callPackage ../packages/musicbrainz-server/package.nix {
    dbDefs = dbDefsFile;
  };

  sirConfigFile = pkgs.writeText "sir-config.ini" ''
    [database]
    dbname = ${cfg.postgresql.name}
    host = ${cfg.postgresql.host}
    password = ${cfg.postgresql.password}
    port = ${toString cfg.postgresql.port}
    user = ${cfg.postgresql.user}

    [solr]
    uri = http://${cfg.solr.host}:${toString cfg.solr.port}/solr
    batch_size = 60
    retries = 3
    backoff_factor = 1

    [sir]
    import_threads = 2
    query_batch_size = 20000
    wscompat = on
    poll_interval = ${toString cfg.sir.pollInterval}
    live_index_batch_size = 500
    index_limit = 40000
    max_retries = 4

    [sentry]
    dsn =
  '';

  sirPackage = pkgs.callPackage ../packages/sir/package.nix { configFile = sirConfigFile; };

  solrInit = makeScript "musicbrainz-solr-init" [ pkgs.coreutils ] ''
    home=${solrHome}
    mkdir -p "$home/lib"
    install -m644 ${mbsssssPackage}/share/mbsssss/solr.xml "$home/solr.xml"
    cp -r ${mbsssssPackage}/share/mbsssss/lib/. "$home/lib/"
    install -m644 ${musicbrainzSolrPackage}/share/java/mb-solr.jar "$home/lib/mb-solr.jar"
  '';

  solrSetup = makeScript "musicbrainz-solr-setup" [ pkgs.coreutils pkgs.curl pkgs.gnugrep ] ''
    baseUrl="http://127.0.0.1:${toString cfg.solr.port}"
    for _ in $(seq 1 60); do
      if curl -fsS "$baseUrl/solr/admin/info/system?wt=json" >/dev/null; then
        break
      fi
      sleep 1
    done
    curl -fsS "$baseUrl/solr/admin/info/system?wt=json" >/dev/null

    mbsssss=${mbsssssPackage}/share/mbsssss
    for zip in "$mbsssss"/*.zip; do
      core="$(basename "$zip" .zip)"
      if curl -fsS "$baseUrl/solr/$core/admin/ping" >/dev/null 2>&1; then
        continue
      fi

      uploadFile="$(mktemp)"
      uploadStatus="$(curl -sS -X PUT \
        -H 'Content-Type: application/octet-stream' \
        --data-binary "@$zip" \
        -o "$uploadFile" -w '%{http_code}' \
        "$baseUrl/api/cluster/configs/$core")"
      if [ "$uploadStatus" != "200" ] && ! grep -q 'already exists' "$uploadFile"; then
        cat "$uploadFile" >&2
        rm -f "$uploadFile"
        exit 1
      fi

      shards=1
      if [ "$core" = "recording" ]; then
        shards=4
      fi

      createFile="$(mktemp)"
      createStatus="$(curl -sS -X POST "$baseUrl/api/collections" \
        -H 'Content-Type: application/json' \
        --data-binary "{\"name\":\"$core\",\"config\":\"$core\",\"numShards\":$shards,\"waitForFinalState\":true}" \
        -o "$createFile" -w '%{http_code}')"
      if [ "$createStatus" != "200" ] && ! grep -q 'already exists' "$createFile"; then
        cat "$createFile" >&2
        rm -f "$uploadFile" "$createFile"
        exit 1
      fi

      rm -f "$uploadFile" "$createFile"
    done
  '';

  dbInit =
    makeScript "musicbrainz-db-init"
      [ pkgs.coreutils pkgs.gnugrep pkgs.postgresql pkgs.postgresql.pg_config pkgs.which ]
      ''
        export PGPASSWORD=${lib.escapeShellArg cfg.postgresql.superuserPassword}
        psql="${pkgs.postgresql}/bin/psql"
        psqlArgs=(-h ${lib.escapeShellArg cfg.postgresql.host} -p ${toString cfg.postgresql.port} -U ${lib.escapeShellArg cfg.postgresql.superuser})

        dbExists="$("$psql" "''${psqlArgs[@]}" -d postgres -tAc "SELECT 1 FROM pg_database WHERE datname = '${cfg.postgresql.name}'")"
        if [ -z "$dbExists" ]; then
          ${musicbrainzServerPackage}/share/musicbrainz-server/admin/InitDb.pl \
            --database=READWRITE --createdb --clean --quiet
        else
          schemaExists="$("$psql" "''${psqlArgs[@]}" -d ${lib.escapeShellArg cfg.postgresql.name} -tAc \
            "SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname = 'musicbrainz' AND c.relname = 'artist'")"
          if [ -z "$schemaExists" ]; then
            ${musicbrainzServerPackage}/share/musicbrainz-server/admin/InitDb.pl \
              --database=READWRITE --clean --quiet
          fi
        fi
      '';

  musicbrainzImportDb =
    makeScript "musicbrainz-import-db"
      [
        pkgs.bzip2
        pkgs.coreutils
        pkgs.file
        pkgs.gnutar
        pkgs.gzip
        pkgs.postgresql
        pkgs.postgresql.pg_config
        pkgs.which
        pkgs.xz
      ]
      ''
        usage() {
          cat <<'EOF'
        Usage: musicbrainz-import-db DUMP...

        Replace the configured MusicBrainz database with data imported from one
        or more MusicBrainz database dumps.

        DUMP may be a PostgreSQL COPY file, a gzip/bzip2/xz tar archive, a
        directory of COPY files, or a directory containing an mbdump directory.
        EOF
        }

        if [ "$#" -eq 0 ]; then
          usage >&2
          exit 64
        fi
        case "$1" in
          -h|--help)
            usage
            exit 0
            ;;
        esac

        appRoot="${musicbrainzServerPackage}/share/musicbrainz-server"

        "$appRoot/admin/psql" -- SYSTEM -v ON_ERROR_STOP=1 \
          -c "DROP DATABASE IF EXISTS \"${cfg.postgresql.name}\" WITH (FORCE)"

        exec "$appRoot/admin/InitDb.pl" \
          --database=READWRITE --createdb --import -- "$@"
      '';

  musicbrainzBuildMaterializedTables =
    makeScript "musicbrainz-build-materialized-tables" [ pkgs.coreutils ]
      ''
        usage() {
          cat <<'EOF'
        Usage: musicbrainz-build-materialized-tables [--force] [TABLE...]

        Populate MusicBrainz materialized tables. With no TABLE arguments, all
        materialized tables are built. Options are passed to
        admin/BuildMaterializedTables.

        Tables: all area_containment artist_release artist_release_group
                recording_first_release_date release_first_release_date
        EOF
        }

        case "''${1:-}" in
          -h|--help)
            usage
            exit 0
            ;;
        esac

        if [ "$#" -eq 0 ]; then
          set -- all
        fi

        exec "${musicbrainzServerPackage}/share/musicbrainz-server/admin/BuildMaterializedTables" \
          --database=MAINTENANCE "$@"
      '';
in
{
  options.services.musicbrainz-server = {
    enable = mkEnableOption "MusicBrainz Server";

    package = mkOption {
      type = types.package;
      default = musicbrainzServerPackage;
      description = "MusicBrainz Server package to use.";
    };

    dbDefs = mkOption {
      type = types.nullOr types.path;
      default = null;
      description = "Custom DBDefs.pm file. When null, one is generated from the module options.";
    };

    port = mkOption {
      type = types.port;
      default = 5000;
      description = "Port on which the MusicBrainz web server listens.";
    };

    webServer = mkOption {
      type = types.str;
      default = "localhost:${toString config.services.musicbrainz-server.port}";
      description = "Host and port used in generated MusicBrainz URLs.";
    };

    workers = mkOption {
      type = types.ints.positive;
      default = 10;
      description = "Number of Starlet workers.";
    };

    postgresql = {
      createLocally = mkOption {
        type = types.bool;
        default = true;
        description = "Whether to enable and configure a local PostgreSQL service.";
      };

      initialize = mkOption {
        type = types.bool;
        default = true;
        description = "Whether to initialize the MusicBrainz schema and default rows.";
      };

      name = mkOption {
        type = types.str;
        default = "musicbrainz";
        description = "PostgreSQL database name.";
      };

      user = mkOption {
        type = types.str;
        default = "musicbrainz";
        description = "PostgreSQL database user.";
      };

      password = mkOption {
        type = types.str;
        default = "";
        description = "PostgreSQL database password.";
      };

      host = mkOption {
        type = types.str;
        default = "127.0.0.1";
        description = "PostgreSQL server host.";
      };

      port = mkOption {
        type = types.port;
        default = 5432;
        description = "PostgreSQL server port.";
      };

      superuser = mkOption {
        type = types.str;
        default = "postgres";
        description = "PostgreSQL superuser used for schema initialization.";
      };

      superuserPassword = mkOption {
        type = types.str;
        default = "";
        description = "Password for the PostgreSQL superuser used during initialization.";
      };
    };

    solr = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "Whether to run a local Apache Solr service with MusicBrainz configsets.";
      };

      host = mkOption {
        type = types.str;
        default = "127.0.0.1";
        description = "Solr host.";
      };

      port = mkOption {
        type = types.port;
        default = 8983;
        description = "Solr HTTP port.";
      };

      package = mkOption {
        type = types.package;
        default = solrPackage;
        description = "Apache Solr package to use.";
      };
    };

    sir = {
      enable = mkOption {
        type = types.bool;
        default = true;
        description = "Whether to run the SIR live indexing daemon.";
      };

      setup = mkOption {
        type = types.bool;
        default = true;
        description = "Whether to initialize the SIR database schema.";
      };

      pollInterval = mkOption {
        type = types.ints.positive;
        default = 5;
        description = "SIR pending-data poll interval in seconds.";
      };

      package = mkOption {
        type = types.package;
        default = sirPackage;
        description = "SIR package to use (configured for the local database and Solr).";
      };
    };
  };

  config = mkIf cfg.enable {
    users.groups.musicbrainz = { };
    users.users.musicbrainz = {
      isSystemUser = true;
      group = "musicbrainz";
      home = "/var/lib/musicbrainz";
    };

    users.groups.musicbrainz-solr = { };
    users.users.musicbrainz-solr = {
      isSystemUser = true;
      group = "musicbrainz-solr";
      home = solrHome;
    };

    services.redis.package = mkDefault pkgs.valkey;
    services.redis.servers."" = {
      enable = mkDefault true;
      bind = mkDefault "127.0.0.1";
      port = mkDefault 6379;
    };

    environment.systemPackages = [
      musicbrainzImportDb
      musicbrainzBuildMaterializedTables
    ];

    services.postgresql = mkIf cfg.postgresql.createLocally {
      enable = mkDefault true;
      authentication = mkForce ''
        local all all trust
        host all all 127.0.0.1/32 trust
        host all all ::1/128 trust
      '';
    };

    systemd.services.musicbrainz-db-init = mkIf cfg.postgresql.initialize {
      description = "Initialize MusicBrainz PostgreSQL schema";
      wantedBy = [ "multi-user.target" ];
      requires =
        optional cfg.postgresql.createLocally "postgresql.service"
        ++ optional cfg.postgresql.createLocally "postgresql-setup.service";
      after =
        optional cfg.postgresql.createLocally "postgresql.service"
        ++ optional cfg.postgresql.createLocally "postgresql-setup.service";

      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        User = "musicbrainz";
        Group = "musicbrainz";
        ExecStart = "${dbInit}/bin/musicbrainz-db-init";
      };
    };

    systemd.services.musicbrainz-server = {
      description = "MusicBrainz Server";
      wantedBy = [ "multi-user.target" ];
      requires = optional cfg.postgresql.initialize "musicbrainz-db-init.service" ++ [ "redis.service" ];
      after = [
        "network.target"
        "redis.service"
      ]
      ++ optional cfg.postgresql.initialize "musicbrainz-db-init.service";

      environment = {
        HOME = "/var/lib/musicbrainz";
        STARLET_MAX_WORKERS = toString cfg.workers;
      };

      serviceConfig = {
        Type = "simple";
        User = "musicbrainz";
        Group = "musicbrainz";
        StateDirectory = "musicbrainz";
        ExecStart = "${cfg.package}/bin/musicbrainz-server --port ${toString cfg.port}";
        Restart = "on-failure";
      };
    };

    systemd.services.musicbrainz-solr = mkIf cfg.solr.enable {
      description = "Apache Solr for MusicBrainz";
      wantedBy = [ "multi-user.target" ];
      after = [ "network.target" ];

      environment = {
        SOLR_HOME = solrHome;
        SOLR_LOGS_DIR = solrLogs;
        SOLR_PID_DIR = solrRun;
        SOLR_OPTS = "-Dsolr.sharedLib=${solrHome}/lib -Djetty.host=127.0.0.1";
      };

      serviceConfig = {
        Type = "simple";
        User = "musicbrainz-solr";
        Group = "musicbrainz-solr";
        StateDirectory = "musicbrainz-solr";
        LogsDirectory = "musicbrainz-solr";
        RuntimeDirectory = "musicbrainz-solr";
        ExecStartPre = "${solrInit}/bin/musicbrainz-solr-init";
        ExecStart = "${cfg.solr.package}/bin/solr start -c -f -p ${toString cfg.solr.port}";
        Restart = "on-failure";
      };
    };

    systemd.services.musicbrainz-solr-setup = mkIf cfg.solr.enable {
      description = "Create MusicBrainz Solr configsets and collections";
      wantedBy = [ "multi-user.target" ];
      requires = [ "musicbrainz-solr.service" ];
      after = [ "musicbrainz-solr.service" ];

      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = "${solrSetup}/bin/musicbrainz-solr-setup";
      };
    };

    systemd.services.musicbrainz-sir-setup = mkIf (cfg.sir.enable && cfg.sir.setup) {
      description = "Initialize MusicBrainz SIR database schema";
      wantedBy = [ "multi-user.target" ];
      requires =
        optional cfg.postgresql.initialize "musicbrainz-db-init.service"
        ++ optional cfg.solr.enable "musicbrainz-solr-setup.service";
      after =
        optional cfg.postgresql.initialize "musicbrainz-db-init.service"
        ++ optional cfg.solr.enable "musicbrainz-solr-setup.service";

      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        User = "musicbrainz";
        Group = "musicbrainz";
        ExecStart = "${cfg.sir.package}/bin/sir setup";
      };
    };

    systemd.services.musicbrainz-sir = mkIf cfg.sir.enable {
      description = "MusicBrainz Search Index Rebuilder";
      wantedBy = [ "multi-user.target" ];
      requires =
        optional cfg.sir.setup "musicbrainz-sir-setup.service"
        ++ optional cfg.solr.enable "musicbrainz-solr-setup.service";
      after =
        optional cfg.sir.setup "musicbrainz-sir-setup.service"
        ++ optional cfg.solr.enable "musicbrainz-solr-setup.service";

      serviceConfig = {
        Type = "simple";
        User = "musicbrainz";
        Group = "musicbrainz";
        ExecStart = "${cfg.sir.package}/bin/sir live";
        Restart = "on-failure";
        RestartSec = 5;
      };
    };
  };
}
