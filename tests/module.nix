{
  nixpkgs,
  pkgs,
  module,
}:

let
  evaluate =
    settings:
    (nixpkgs.lib.nixosSystem {
      system = pkgs.stdenv.hostPlatform.system;
      modules = [
        module
        {
          boot.isContainer = true;
          system.stateVersion = "26.05";
          users.groups.client.gid = 1100;
          users.users = {
            alice = {
              isNormalUser = true;
              uid = 1200;
              group = "client";
            };
            dynamic.isNormalUser = true;
          };
          programs.flclashx = settings;
        }
      ];
    }).config;
  disabled = evaluate { };
  enabled = evaluate {
    enable = true;
    user = "alice";
    tunInterface = "TestTun";
  };
  systemWide = evaluate {
    enable = true;
    user = "alice";
    autostart = true;
  };
  valid = config: builtins.all (item: item.assertion) config.assertions;
  invalid =
    user:
    !(valid (evaluate {
      enable = true;
      inherit user;
    }));
  helper = enabled.systemd.services.flclashx-helper;
in
assert valid disabled;
assert !(disabled.systemd.services ? flclashx-helper);
assert !(disabled.systemd.user.paths ? flclashx-autostart);
assert !(disabled.systemd.user.services ? flclashx-autostart);
assert !(disabled.environment.etc ? "xdg/autostart/FlClashX.desktop");
assert valid enabled;
assert !(enabled.systemd.services ? flclashx-install);
assert !(enabled.environment.etc ? "xdg/autostart/FlClashX.desktop");
assert enabled.systemd.user.paths.flclashx-autostart.unitConfig.ConditionUser == "alice";
assert enabled.systemd.user.services.flclashx-autostart.unitConfig.ConditionUser == "alice";
assert valid systemWide;
assert
  systemWide.environment.etc."xdg/autostart/FlClashX.desktop".source
  == "${systemWide.programs.flclashx.package}/share/applications/flclashx.desktop";
assert systemWide.systemd.user.paths ? flclashx-autostart;
assert builtins.elem "TestTun" enabled.networking.firewall.trustedInterfaces;
assert helper.environment.FLCLASH_HELPER_OWNER_UID == "1200";
assert helper.environment.FLCLASH_HELPER_OWNER_GID == "1100";
assert helper.serviceConfig.Group == "1100";
assert builtins.all invalid [
  ""
  "root"
  "missing"
  "dynamic"
];
pkgs.runCommand "flclashx-module" { } "touch $out"
