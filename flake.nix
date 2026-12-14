{
  description = "FlClash desktop app built from source with the Concord core";

  inputs = {
    nixpkgs.url = "https://channels.nixos.org/nixos-unstable/nixexprs.tar.zst";

    flclash-src = {
      url = "github:concord-net/FlClash/pre";
      flake = false;
    };

    prism-ui-src = {
      url = "github:chen08209/prism_ui/54d965df44e240c26b9d41460cd0b37fb86d2126";
      flake = false;
    };

    concord-src = {
      url = "github:concord-net/concord/b7828ab388e230a3cb85219d937a35a52be93cb7";
      flake = false;
    };

    concord = {
      url = "github:HuaDeity/concord-nix";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.concord-src.follows = "concord-src";
    };
  };

  nixConfig = {
    extra-substituters = [ "https://huadeity.cachix.org" ];
    extra-trusted-public-keys = [
      "huadeity.cachix.org-1:p5RSl+yBzqtjWQZI3gRpvSd7nZXjtscNVAtb1nDo1As="
    ];
  };

  outputs =
    { nixpkgs, flclash-src, prism-ui-src, concord-src, concord, ... }:
    let
      buildFor = system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
        in
        pkgs.callPackage ./pkgs/flclash.nix {
          src = flclash-src;
          prismUiSrc = prism-ui-src;
          concordSrc = concord-src;
          concordCore = concord.packages.${system}.concord;
          rustPlatform = pkgs.makeRustPlatform {
            inherit (pkgs.rustPackages_1_100) cargo rustc;
          };
        };
    in
    {
      apps.aarch64-darwin.build-macos = {
        type = "app";
        meta.description = "Build FlClash.app from source with Xcode on Apple Silicon";
        program = "${buildFor "aarch64-darwin"}/bin/build-macos";
      };
      packages = nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] (system:
        let flclash = buildFor system; in {
          inherit flclash;
          flclash-rs = flclash;
          default = flclash;
        });
    };
}
