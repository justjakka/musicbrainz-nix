{ pkgs, ... }:

pkgs.testers.runNixOSTest {
  name = "musicbrainz-server-module";

  nodes.machine =
    { ... }:
    {
      imports = [ ../modules/musicbrainz-server.nix ];

      virtualisation = {
        memorySize = 4096;
        cores = 4;
      };

      environment.systemPackages = [ pkgs.curl ];

      services.musicbrainz-server = {
        enable = true;
        workers = 2;
      };
    };

  testScript = ''
    machine.wait_for_unit("postgresql.service")
    machine.wait_for_unit("postgresql-setup.service")
    machine.wait_for_unit("redis.service")
    machine.wait_for_unit("musicbrainz-db-init.service", timeout=300)
    machine.wait_for_unit("musicbrainz-solr.service", timeout=120)
    machine.wait_for_unit("musicbrainz-solr-setup.service", timeout=300)
    machine.wait_for_unit("musicbrainz-server.service", timeout=120)
    machine.wait_for_unit("musicbrainz-sir.service", timeout=180)
    machine.wait_for_open_port(5000)
    machine.wait_for_open_port(8983)

    machine.succeed(
      "curl -fsS http://127.0.0.1:5000/static/build/rev-manifest.json | grep -q '\"runtime\"'"
    )
    machine.succeed(
      "curl -fsS http://127.0.0.1:5000/ | grep -qi 'MusicBrainz'"
    )
    machine.succeed(
      "curl -fsS 'http://127.0.0.1:5000/ws/2/artist/89ad4ac3-39f7-470e-963a-56509c546377?fmt=json' | grep -q 'Various Artists'"
    )
    machine.succeed(
      "curl -fsS 'http://127.0.0.1:8983/solr/artist/select?q=*:*&rows=0&wt=mbjson' >/dev/null"
    )
    machine.wait_until_succeeds(
      "journalctl -u musicbrainz-sir --no-pager | grep -q 'Starting polling loop'",
      timeout=60,
    )
    machine.succeed("systemctl is-active --quiet musicbrainz-sir.service")

    machine.succeed("command -v musicbrainz-import-db")
    machine.succeed("command -v musicbrainz-build-materialized-tables")
    machine.succeed("musicbrainz-import-db --help | grep -q 'Usage:'")
    machine.succeed("musicbrainz-build-materialized-tables --help | grep -q 'Usage:'")
    machine.succeed("musicbrainz-build-materialized-tables")

    # Verify the import wrapper drops/recreates the database and imports from a
    # dump directory. The fixture is intentionally data-less but exercises the
    # full InitDb --createdb --import path.
    machine.succeed(
      "mkdir -p /tmp/mb-dump/mbdump && echo 31 > /tmp/mb-dump/mbdump/SCHEMA_SEQUENCE && echo test > /tmp/mb-dump/mbdump/TIMESTAMP"
    )
    machine.succeed("musicbrainz-import-db /tmp/mb-dump")
  '';
}
