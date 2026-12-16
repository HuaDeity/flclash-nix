self:
{ config, lib, pkgs, ... }:

let
  cfg = config.programs.flclash;
  system = pkgs.stdenv.hostPlatform.system;
  owner = if cfg.user == null then null else config.users.users.${cfg.user} or null;
in
{
  options.programs.flclash = {
    enable = lib.mkEnableOption "system-wide installation of FlClash";
    package = lib.mkPackageOption self.packages.${system} "flclash" {
      pkgsText = "inputs.flclash.packages.${system}";
    };
    autostart = lib.mkEnableOption "starting FlClash at login for all users in XDG-compatible sessions";
    tunMode = lib.mkEnableOption "the privileged FlClash helper for TUN mode";
    user = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "alice";
      description = "Local desktop user allowed to use the TUN helper. Required with tunMode.";
    };
  };

  config = {
    environment.systemPackages = lib.mkIf cfg.enable [ cfg.package ];

    environment.etc."xdg/autostart/com.follow.clash.desktop" = lib.mkIf (cfg.enable && cfg.autostart) {
      source = "${cfg.package}/share/applications/com.follow.clash.desktop";
    };

    assertions = [
      {
        assertion = !cfg.tunMode || (owner != null && owner.isNormalUser);
        message = "Set programs.flclash.user to a normal NixOS user when enabling tunMode.";
      }
    ];

    systemd.services.flclash-helper = lib.mkIf (cfg.tunMode && owner != null) {
      description = "FlClash privileged core launcher for TUN mode";
      wantedBy = [ "multi-user.target" ];
      after = [ "nftables.service" "iptables.service" ];
      startLimitIntervalSec = 60;
      startLimitBurst = 5;

      # NixOS can allocate user and group IDs at activation time.
      script = ''
        export FLCLASH_HELPER_OWNER_UID="$(id -u -- ${lib.escapeShellArg owner.name})"
        export FLCLASH_HELPER_OWNER_GID="$(id -g -- ${lib.escapeShellArg owner.name})"
        exec ${cfg.package}/app/flclash/FlClashHelperService
      '';

      serviceConfig = {
        Group = owner.group;
        RuntimeDirectory = "flclash";
        Restart = "on-failure";
        RestartSec = 5;
      };
    };
  };
}
