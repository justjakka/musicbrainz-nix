{
  description = "Nix packages and NixOS module for MusicBrainz Server";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flakelight-treefmt = {
      url = "github:m15a/flakelight-treefmt";
      inputs.flakelight.inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    { flakelight-treefmt, ... }@inputs:
    let
      mbsssss = import ./packages/mbsssss/package.nix;
      musicbrainz-server = import ./packages/musicbrainz-server/package.nix;
      musicbrainz-solr = import ./packages/musicbrainz-solr/package.nix;
      sir = import ./packages/sir/package.nix;
      solr = import ./packages/solr/package.nix;
    in
    flakelight-treefmt ./. {
      inherit inputs;

      pname = "musicbrainz-server";
      nixosModule = import ./modules/musicbrainz-server.nix;
      packages = {
        default = musicbrainz-server;
        inherit
          mbsssss
          musicbrainz-server
          musicbrainz-solr
          sir
          solr
          ;
      };
      checks = {
        nixos-musicbrainz-server =
          pkgs:
          if pkgs.stdenv.hostPlatform.system == "x86_64-linux" then
            import ./tests/musicbrainz-server.nix { inherit pkgs; }
          else
            pkgs.emptyFile;

        nixos-musicbrainz-server-module =
          pkgs:
          if pkgs.stdenv.hostPlatform.system == "x86_64-linux" then
            import ./tests/musicbrainz-server-module.nix { inherit pkgs; }
          else
            pkgs.emptyFile;

        nixos-sir =
          pkgs:
          if pkgs.stdenv.hostPlatform.system == "x86_64-linux" then
            import ./tests/sir.nix { inherit pkgs; }
          else
            pkgs.emptyFile;

        nixos-solr =
          pkgs:
          if pkgs.stdenv.hostPlatform.system == "x86_64-linux" then
            import ./tests/solr.nix { inherit pkgs; }
          else
            pkgs.emptyFile;
      };

      devShell.packages =
        pkgs: with pkgs; [
          nixd
          nil
          nixfmt
        ];

      treefmtConfig.programs.nixfmt.enable = true;
    };
}
