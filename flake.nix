{
  description = "a gleam project";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${ system };
      in
      {
        devShell = with pkgs; pkgs.mkShell {
          buildInputs = [
            gleam
            bun
            inotify-tools
            erlang_28
            beam27Packages.rebar3
            tailwindcss_4
          ];
        };
        shellHook = ''
          export LD_LIBRARY_PATH="${pkgs.stdenv.cc.cc.lib.outPath}/lib:$LD_LIBRARY_PATH"
        '';
      }
    );
}

