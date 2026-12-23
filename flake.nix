{
  description = "AMD XDNA userspace for NixOS with an optional Ryzen AI diagnostic";
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs =
    { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = nixpkgs.legacyPackages.${system};
      packages = self.packages.${system};
    in
    {
      packages.${system} = rec {
        xrt = pkgs.callPackage ./pkgs/xrt { };
        xrt-plugin-amdxdna = pkgs.callPackage ./pkgs/xrt-plugin-amdxdna { inherit xrt; };
        xrt-combined = pkgs.callPackage ./pkgs/xrt-combined { inherit xrt xrt-plugin-amdxdna; };
        default = xrt-combined;
        ryzen-ai-probe = pkgs.callPackage ./pkgs/ryzen-ai-probe { inherit xrt-combined; };
      };

      checks.${system} = import ./checks.nix {
        inherit
          self
          pkgs
          nixpkgs
          system
          packages
          ;
      };
      nixosModules.default = import ./module.nix { inherit packages; };
    };
}
