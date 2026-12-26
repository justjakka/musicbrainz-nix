{ pkgs, ... }:

let
  musicbrainz-server = pkgs.callPackage ../packages/musicbrainz-server/package.nix { };
in
pkgs.testers.runNixOSTest {
  name = "musicbrainz-server-daemon";

  nodes.machine =
    { pkgs, ... }:
    {
      virtualisation = {
        memorySize = 2048;
        cores = 2;
      };

      environment.systemPackages = [ pkgs.curl ];

      users.groups.musicbrainz = { };
      users.users.musicbrainz = {
        isSystemUser = true;
        group = "musicbrainz";
        home = "/var/lib/musicbrainz";
        createHome = true;
      };

      systemd.services.musicbrainz-server = {
        description = "MusicBrainz Server";
        wantedBy = [ "multi-user.target" ];
        after = [ "network.target" ];

        environment = {
          HOME = "/var/lib/musicbrainz";
          STARLET_MAX_WORKERS = "2";
        };

        serviceConfig = {
          Type = "simple";
          User = "musicbrainz";
          Group = "musicbrainz";
          ExecStart = "${musicbrainz-server}/bin/musicbrainz-server --port 18080";
          Restart = "on-failure";
        };
      };
    };

  testScript = ''
    machine.wait_for_unit("musicbrainz-server.service")
    machine.wait_for_open_port(18080)
    machine.succeed(
      "curl -fsS http://127.0.0.1:18080/static/build/rev-manifest.json | grep -q '\"runtime\"'"
    )
  '';
}
