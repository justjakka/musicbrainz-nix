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
      musicbrainz-server = { callPackage }: callPackage ./packages/musicbrainz-server/package.nix { };
    in
    flakelight-treefmt ./. {
      inherit inputs;

      pname = "musicbrainz-server";
      packages = {
        default = musicbrainz-server;
        inherit musicbrainz-server;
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
