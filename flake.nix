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
      checks = pkgs: {
        nixos-musicbrainz-server = import ./tests/musicbrainz-server.nix { inherit pkgs; };
        nixos-musicbrainz-server-module =
          if pkgs.stdenv.hostPlatform.isLinux then
            import ./tests/musicbrainz-server-module.nix { inherit pkgs; }
          else
            pkgs.emptyFile;
        nixos-sir = import ./tests/sir.nix { inherit pkgs; };
        nixos-solr = import ./tests/solr.nix { inherit pkgs; };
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
