{
  # The tools for this repository: `nix develop`, or direnv (`.envrc`).
  description = "syndicate: Typst package (Atom and RSS feeds)";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs =
    { nixpkgs, ... }:
    let
      systems = [
        "aarch64-darwin"
        "aarch64-linux"
        "x86_64-linux"
      ];
      forAllSystems =
        f:
        nixpkgs.lib.genAttrs systems (
          system:
          f (
            import nixpkgs {
              inherit system;
            }
          )
        );
      # One formatter per file type (treefmt.toml). `nix fmt`, `just fmt`, CI
      # and Zed's format on save all run this, so the output is the same.
      treefmt =
        pkgs:
        pkgs.writeShellApplication {
          name = "treefmt";
          runtimeInputs = [
            pkgs.typstyle
            pkgs.nixfmt
            pkgs.prettier
            pkgs.taplo
            pkgs.just
          ];
          text = ''exec ${pkgs.lib.getExe pkgs.treefmt} "$@"'';
        };
    in
    {
      devShells = forAllSystems (pkgs: {
        default = pkgs.mkShellNoCC {
          packages = [
            (treefmt pkgs)
            pkgs.typst
            pkgs.just
            pkgs.typos
            # `just submit`
            pkgs.gh
            # `just test`: the typst eval check of the manual
            pkgs.jq
          ];
        };
      });
      formatter = forAllSystems treefmt;
    };
}
