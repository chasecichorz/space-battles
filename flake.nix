{
  description = "Space Battles: an audio space combat game";

  # Same nixpkgs as Chase's desktop (2026-12-08), so Godot comes ready-built.
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/4d32be5ef474bfdd57d7074c70e61e1f029b62af";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};

      game = pkgs.callPackage ./sona/package.nix { };
    in {
      packages.${system}.default = game;
      apps.${system}.default = {
        type = "app";
        program = "${game}/bin/space-battles";
      };
    };
}
