{
  description = "chiefnoah's NUR package repository";
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    # Keep Gufo's own ROCm 10.1 / nixpkgs pins intact for gufo.cachix.org cache hits.
    gufo.url = "github:gufo-org/gufo/v0.45.0";
    tranquil-pds = {
      url = "git+https://tangled.org/tranquil.farm/tranquil-pds?ref=refs/tags/v0.8.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    pre-commit-hooks = {
      url = "github:cachix/git-hooks.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };
  outputs =
    {
      self,
      nixpkgs,
      gufo,
      pre-commit-hooks,
      tranquil-pds,
    }:
    let
      forAllSystems = nixpkgs.lib.genAttrs nixpkgs.lib.systems.flakeExposed;
    in
    {
      devShells = forAllSystems (
        system:
        let
          pkgs = import nixpkgs { inherit system; };
        in
        {
          default = pkgs.mkShell {
            inherit (self.checks.${system}.pre-commit-check) shellHook;
            packages = [ pkgs.rc ] ++ self.checks.${system}.pre-commit-check.enabledPackages;
          };
        }
      );
      legacyPackages = forAllSystems (
        system:
        import ./default.nix {
          pkgs = import nixpkgs { inherit system; };
          gufo = gufo.packages.${system}.release or null;
          gufo-sdk = gufo.packages.${system}.release-sdk or null;
          tranquil-pds = tranquil-pds.packages.${system}.tranquil-pds;
        }
      );
      packages = forAllSystems (
        system: nixpkgs.lib.filterAttrs (_: v: nixpkgs.lib.isDerivation v) self.legacyPackages.${system}
      );
      checks = forAllSystems (
        system:
        {
          deslop-please-git-hook =
            nixpkgs.legacyPackages.${system}.callPackage ./tests/deslop-please-git-hook.nix
              {
                inherit pre-commit-hooks;
                inherit (self.packages.${system}) deslop-please;
              };
          mr-boxington-modules = nixpkgs.legacyPackages.${system}.callPackage ./tests/mr-boxington.nix { };
          noalloc-git-hook = nixpkgs.legacyPackages.${system}.callPackage ./tests/noalloc-git-hook.nix {
            inherit pre-commit-hooks;
            inherit (self.packages.${system}) noalloc;
          };
          rcsh-language-server = self.packages.${system}.rcsh-language-server;
          tranquil-pds-vendor = self.packages.${system}.tranquil-pds.cargoDeps;
          pre-commit-check = pre-commit-hooks.lib.${system}.run {
            src = ./.;
            hooks = {
              check-merge-conflicts.enable = true;
              check-json.enable = true;
              deadnix.enable = true;
              end-of-file-fixer.enable = true;
              nixfmt.enable = true;
              statix.enable = true;
              trim-trailing-whitespace.enable = true;
            };
          };
        }
        //
          nixpkgs.lib.optionalAttrs
            (builtins.elem system [
              "aarch64-darwin"
              "aarch64-linux"
              "x86_64-linux"
            ])
            {
              rc2 = self.packages.${system}.rc2;
            }
        // nixpkgs.lib.optionalAttrs (system == "x86_64-linux") {
          gufo = nixpkgs.legacyPackages.x86_64-linux.callPackage ./tests/gufo.nix {
            inherit gufo;
          };
        }
      );
      formatter = forAllSystems (system: nixpkgs.legacyPackages.${system}.nixfmt);
      nixosModules = (import ./nixos-modules) // {
        gufo = import ./nixos-modules/gufo.nix { inherit gufo; };
      };
      homeModules = (import ./home-modules) // {
        gufo = import ./home-modules/gufo.nix { inherit gufo; };
      };
      darwinModules = import ./darwin-modules;
      lib.gitHooksModules = import ./git-hooks-modules;
      # flakeModules = import ./flake-modules;
    };
}
