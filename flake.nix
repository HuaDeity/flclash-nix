{
  description = "FlClash desktop app built from source with the Concord core";

  inputs = {
    nixpkgs.url = "https://channels.nixos.org/nixos-unstable/nixexprs.tar.zst";

    flclash-src = {
      url = "github:concord-net/FlClash/v0.9.6-pre.3+1";
      flake = false;
    };

    prism-ui-src = {
      url = "github:chen08209/prism_ui/main";
      flake = false;
    };

    concord-src = {
      url = "github:concord-net/concord/main";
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
      revisions = "${flclash-src.rev}:${concord-src.rev}:${prism-ui-src.rev}";
      expected = (builtins.fromJSON (builtins.readFile ./pkgs/pubspec.json)).sourceHash;
    in
    assert nixpkgs.lib.assertMsg (builtins.hashString "sha256" revisions == expected)
      "FlClash and its submodules are out of sync. Run ./update.sh on main or restore the release lock file.";
    {
      packages = nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] (system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          flclash = pkgs.callPackage ./pkgs/flclash.nix {
            src = flclash-src;
            prismUiSrc = prism-ui-src;
            concordCore = concord.packages.${system}.concord;
            rustPlatform = pkgs.makeRustPlatform {
              inherit (pkgs.rustPackages_1_100) cargo rustc;
            };
          };
        in
        {
          inherit flclash;
          default = flclash;
        });
    };
}
