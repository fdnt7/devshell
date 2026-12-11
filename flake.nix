{
  description = "My dev shell for every project, with my git hooks";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    treefmt-nix = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      self,
      nixpkgs,
      treefmt-nix,
    }:
    let
      lib = import ./lib { inherit treefmt-nix; };
      systems = [ "x86_64-linux" ];
      forAllSystems = nixpkgs.lib.genAttrs systems;
      outputs = lib.mkOutputs { inherit self nixpkgs systems; } (_: {
        treefmt = ./treefmt.nix;
      });
    in
    outputs
    // {
      inherit lib;

      # The hooks' commands, for `nix build` and anyone wanting them alone
      packages = forAllSystems (system: lib.hooks nixpkgs.legacyPackages.${system});

      # `nix flake check` runs the hooks' tests beside mkOutputs' checks.
      checks = forAllSystems (
        system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        outputs.checks.${system}
        // {
          ai-disclosure =
            pkgs.runCommand "ai-disclosure-tests" { nativeBuildInputs = [ pkgs.gitMinimal ]; }
              ''
                bash ${./tests/ai-disclosure.sh} ${pkgs.lib.getExe self.packages.${system}.ai-disclosure}
                touch $out
              '';
        }
      );
    };
}
