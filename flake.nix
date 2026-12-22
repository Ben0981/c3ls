{
  description = "C3 language server and formatter";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    flake-utils.url = "github:numtide/flake-utils";
    c3c = {
      url = "github:c3lang/c3c";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        flake-utils.follows = "flake-utils";
      };
    };
  };

  outputs = { self, nixpkgs, flake-utils, c3c }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
        c3Compiler = c3c.packages.${system}.c3c;
      in
      {
        packages = {
          default = self.packages.${system}.c3ls;
          c3ls = pkgs.stdenv.mkDerivation {
            pname = "c3ls";
            version = self.shortRev or "dirty";
            src = ./.;
            nativeBuildInputs = [ c3Compiler ];
            buildPhase = "HOME=$TMPDIR c3c build -O2";
            installPhase = "install -Dm755 build/c3ls $out/bin/c3ls";
          };
        };

        devShells.default = pkgs.mkShell {
          packages = [ c3Compiler ];
        };
      });
}
