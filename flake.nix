{
  description = "FlClash desktop app built from source with the Concord core";

  inputs = {
    nixpkgs.url = "https://channels.nixos.org/nixos-unstable/nixexprs.tar.zst";

    flclash-src = {
      url = "github:concord-net/FlClash/pre";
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
    { self, nixpkgs, flclash-src, prism-ui-src, concord, ... }:
    {
      homeManagerModules.default = import ./modules/home-manager.nix self;
      nixosModules.default = import ./modules/nixos.nix self;

      packages = nixpkgs.lib.genAttrs [ "x86_64-linux" "aarch64-linux" ] (system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          update = pkgs.writeShellApplication {
            name = "update-flclash";
            runtimeInputs = with pkgs; [ gitMinimal gh jq yq-go coreutils gawk gnused ];
            text = ''exec ${pkgs.bash}/bin/bash ${./update.sh} "$@"'';
          };
          flclash = pkgs.callPackage ./pkgs/flclash.nix {
            inherit update;
            src = flclash-src;
            prismUiSrc = prism-ui-src;
            concordCore = concord.packages.${system}.concord;
            rustPlatform = pkgs.rustPackages_1_100.rustPlatform;
          };
        in
        {
          inherit flclash update;
          default = flclash;
        });
    };
}
