{ pkgs, ... }:

let
  sirConfig = pkgs.writeText "sir-config.ini" ''
    [database]
    dbname = musicbrainz
    host = 127.0.0.1
    password =
    port = 5432
    user = musicbrainz

    [solr]
    uri = http://127.0.0.1:18983/solr
    batch_size = 60
    retries = 1
    backoff_factor = 1

    [sir]
    import_threads = 1
    query_batch_size = 100
    wscompat = off
    poll_interval = 1
    live_index_batch_size = 100
    index_limit = 40000
    max_retries = 1

    [sentry]
    dsn =
  '';

  mockSolr = pkgs.writeText "mock-solr.py" ''
    import json
    from http.server import BaseHTTPRequestHandler, HTTPServer


    class Handler(BaseHTTPRequestHandler):
        def do_GET(self):
            if self.path.endswith("/admin/ping"):
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.end_headers()
                self.wfile.write(b"{}")
            elif self.path.endswith("/schema/version"):
                self.send_response(200)
                self.send_header("Content-Type", "application/json")
                self.end_headers()
                self.wfile.write(json.dumps({"version": 1.5}).encode())
            else:
                self.send_response(404)
                self.end_headers()

        def log_message(self, format, *args):
            pass


    HTTPServer(("127.0.0.1", 18983), Handler).serve_forever()
  '';
in
pkgs.testers.runNixOSTest {
  name = "sir-daemon";

  nodes.machine =
    { pkgs, lib, ... }:
    let
      sir = pkgs.callPackage ../packages/sir/package.nix { configFile = sirConfig; };
    in
    {
      virtualisation = {
        memorySize = 2048;
        cores = 2;
      };

      environment.systemPackages = [
        pkgs.curl
        pkgs.postgresql
      ];

      users.groups.musicbrainz = { };
      users.users.musicbrainz = {
        isSystemUser = true;
        group = "musicbrainz";
      };

      users.groups.sir = { };
      users.users.sir = {
        isSystemUser = true;
        group = "sir";
      };

      services.postgresql = {
        enable = true;
        package = pkgs.postgresql;
        authentication = lib.mkForce ''
          local all postgres peer map=postgres
          local all all trust
          host all all 127.0.0.1/32 trust
          host all all ::1/128 trust
        '';
        ensureDatabases = [ "musicbrainz" ];
        ensureUsers = [
          {
            name = "musicbrainz";
            ensureDBOwnership = true;
          }
        ];
      };

      systemd.services.mock-solr = {
        description = "Mock Solr for SIR test";
        wantedBy = [ "multi-user.target" ];
        after = [ "network.target" ];

        serviceConfig = {
          Type = "simple";
          DynamicUser = true;
          ExecStart = "${pkgs.python3}/bin/python3 ${mockSolr}";
          Restart = "on-failure";
        };
      };

      systemd.services.musicbrainz-db-init = {
        description = "Create minimal MusicBrainz pending-data table for SIR";
        wantedBy = [ "multi-user.target" ];
        requires = [ "postgresql-setup.service" ];
        after = [ "postgresql-setup.service" ];

        path = [ pkgs.postgresql ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          User = "musicbrainz";
          Group = "musicbrainz";
        };

        script = ''
          psql -h 127.0.0.1 -U musicbrainz -d musicbrainz -v ON_ERROR_STOP=1 <<'SQL'
          CREATE SCHEMA IF NOT EXISTS dbmirror2;
          CREATE TABLE IF NOT EXISTS dbmirror2.pending_data (
            seqid BIGINT,
            xid BIGINT,
            tablename TEXT,
            op "char",
            olddata JSON,
            newdata JSON
          );
          SQL
        '';
      };

      systemd.services.sir-setup = {
        description = "Initialize SIR database schema";
        wantedBy = [ "multi-user.target" ];
        requires = [ "musicbrainz-db-init.service" ];
        after = [ "musicbrainz-db-init.service" ];

        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          User = "sir";
          Group = "sir";
          ExecStart = "${sir}/bin/sir setup";
        };
      };

      systemd.services.sir = {
        description = "MusicBrainz Search Index Rebuilder";
        wantedBy = [ "multi-user.target" ];
        requires = [
          "sir-setup.service"
          "mock-solr.service"
        ];
        after = [
          "sir-setup.service"
          "mock-solr.service"
        ];

        serviceConfig = {
          Type = "simple";
          User = "sir";
          Group = "sir";
          ExecStart = "${sir}/bin/sir live --entity-type artist";
          Restart = "on-failure";
          RestartSec = 1;
        };
      };
    };

  testScript = ''
    machine.wait_for_unit("postgresql.service")
    machine.wait_for_unit("postgresql-setup.service")
    machine.wait_for_unit("mock-solr.service")
    machine.wait_for_unit("musicbrainz-db-init.service")
    machine.wait_for_unit("sir-setup.service")
    machine.wait_for_unit("sir.service")
    machine.wait_until_succeeds(
      "journalctl -u sir --no-pager | grep -q 'Starting polling loop'",
      timeout=60,
    )
    machine.succeed("systemctl is-active --quiet sir.service")
  '';
}
