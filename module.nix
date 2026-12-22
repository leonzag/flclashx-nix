{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.programs.flclashx;
  owner = config.users.users.${cfg.user} or { };
  uid = owner.uid or null;
  gid = config.users.groups.${owner.group or ""}.gid or null;
in
{
  options.programs.flclashx = {
    enable = lib.mkEnableOption "FlClashX with TUN support";
    user = lib.mkOption {
      type = lib.types.str;
      default = "";
      example = "alice";
      description = "User allowed to control the Helper. Set a fixed nonzero UID and primary group GID.";
    };
    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ./package.nix { };
      defaultText = lib.literalExpression "pkgs.callPackage ./package.nix { }";
      description = "FlClashX package containing the matching GUI, Helper and Core.";
    };
    autostart = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Install a system-wide XDG autostart entry.";
    };
    tunInterface = lib.mkOption {
      type = lib.types.str;
      default = "FlClashX";
      description = "TUN interface to trust in the NixOS firewall.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.user != "" && uid != null && uid > 0 && gid != null && gid > 0;
        message = "programs.flclashx.user must name a declared user with a fixed positive UID and primary group GID.";
      }
    ];

    environment.systemPackages = [ cfg.package ];

    # The Helper checks peer credentials and launches the verified Core itself.
    # It must see the GUI's /tmp/FlClashSocket_*.sock in the same namespace.
    systemd.services.flclashx-helper = {
      description = "FlClashX TUN Helper";
      wantedBy = [ "multi-user.target" ];
      wants = [ "network-online.target" ];
      after = [
        "network-online.target"
        "nftables.service"
        "iptables.service"
      ];
      unitConfig = {
        StartLimitIntervalSec = 60;
        StartLimitBurst = 5;
      };
      environment = {
        FLCLASH_HELPER_OWNER_UID = toString uid;
        FLCLASH_HELPER_OWNER_GID = toString gid;
      };
      serviceConfig = {
        Type = "simple";
        ExecStart = "${cfg.package}/share/flclashx/FlClashXHelperService";
        User = "root";
        Group = toString gid;
        RuntimeDirectory = "flclashx";
        RuntimeDirectoryMode = "0755";
        Restart = "on-failure";
        RestartSec = 5;
      };
    };

    environment.etc = lib.mkIf cfg.autostart {
      "xdg/autostart/FlClashX.desktop".source = "${cfg.package}/share/applications/flclashx.desktop";
    };

    networking.firewall.trustedInterfaces = [ cfg.tunInterface ];
  };
}
