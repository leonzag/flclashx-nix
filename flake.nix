{
  description = "FlClashX binary package and NixOS integration without source patches";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.05";

  outputs =
    { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      package = pkgs.callPackage ./package.nix { };
      module = self.nixosModules.default;
    in
    {
      packages.${system} = {
        default = package;
        flclashx = package;
      };
      nixosModules.default = import ./module.nix;
      checks.${system} = {
        inherit package;
        module = import ./tests/module.nix { inherit nixpkgs pkgs module; };
        helper = import ./tests/helper.nix { inherit pkgs module package; };
      };
      formatter.${system} = pkgs.nixfmt-tree;
    };
}
