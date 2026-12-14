self:
{ config, lib, pkgs, ... }:

let
  cfg = config.programs.flclash;
  system = pkgs.stdenv.hostPlatform.system;
in
{
  options.programs.flclash = {
    enable = lib.mkEnableOption "FlClash";
    package = lib.mkPackageOption self.packages.${system} "flclash" {
      pkgsText = "flclash.packages.${system}";
    };
    autostart = lib.mkEnableOption "starting FlClash at login using XDG autostart";
  };

  config = lib.mkIf cfg.enable {
    home.packages = [ cfg.package ];

    xdg.autostart = lib.mkIf cfg.autostart {
      enable = true;
      entries = [ "${cfg.package}/share/applications/com.follow.clash.desktop" ];
    };
  };
}
