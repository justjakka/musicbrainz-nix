{ pkgs, ... }:

let
  solr = pkgs.callPackage ../packages/solr/package.nix { };
in
pkgs.testers.runNixOSTest {
  name = "solr-daemon";

  nodes.machine =
    { pkgs, ... }:
    {
      virtualisation = {
        memorySize = 3072;
        cores = 2;
      };

      environment.systemPackages = [ pkgs.curl ];

      users.groups.solr = { };
      users.users.solr = {
        isSystemUser = true;
        group = "solr";
      };

      systemd.services.solr = {
        description = "Apache Solr";
        wantedBy = [ "multi-user.target" ];
        after = [ "network.target" ];

        environment = {
          SOLR_HOME = "/var/lib/solr";
          SOLR_LOGS_DIR = "/var/log/solr";
          SOLR_PID_DIR = "/run/solr";
        };

        serviceConfig = {
          Type = "simple";
          User = "solr";
          Group = "solr";
          StateDirectory = "solr";
          LogsDirectory = "solr";
          RuntimeDirectory = "solr";
          ExecStartPre = "${pkgs.coreutils}/bin/cp -r --no-preserve=mode,ownership ${solr}/share/solr/server/solr/. /var/lib/solr/";
          ExecStart = "${solr}/bin/solr start -f -p 8983";
          Restart = "on-failure";
        };
      };
    };

  testScript = ''
    machine.wait_for_unit("solr.service")
    machine.wait_for_open_port(8983)
    machine.wait_until_succeeds(
      "curl -fsS 'http://127.0.0.1:8983/solr/admin/info/system?wt=json' | grep -q 'solr-spec-version'",
      timeout=60,
    )
    machine.succeed(
      "curl -fsS 'http://127.0.0.1:8983/solr/admin/info/system?wt=json' | grep -q '9.7.0'"
    )
  '';
}
