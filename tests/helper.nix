{
  pkgs,
  module,
  package,
}:

pkgs.testers.runNixOSTest {
  name = "flclashx-helper";
  nodes.machine = {
    imports = [ module ];
    environment.etc."flclashx-probe.py".source = ./probe.py;
    environment.systemPackages = with pkgs; [
      python3
      dnsutils
      dbus
      xvfb-run
      xdotool
      xwd
      imagemagick
    ];
    hardware.graphics.enable = true;
    virtualisation.memorySize = 2048;
    environment.etc."flclashx-autostart-test.sh".source = ./autostart.sh;
    environment.etc."flclashx-gui-test.sh".text = ''
      set -eu
      data="$HOME/.local/share/com.follow.clashx"
      mkdir -p "$data"
      printf '%s\n' '{"flutter.config":"{\"appSettingProps\":{\"autoLaunch\":true}}"}' > "$data/shared_preferences.json"
      flclashx &
      pid=$!
      trap 'kill "$pid" || true' EXIT
      window=$(timeout 40 xdotool search --sync --onlyvisible --limit 1 --pid "$pid" --name FlClashX)
      test "$(readlink /proc/$pid/exe)" = "${package}/share/flclashx/FlClashX"
      # InitErrorApp also paints a visible window. Only successful startup
      # loads the bundled Rust bridge and publishes the local CLI endpoint.
      for attempt in {1..20}; do
        if test -s "$data/core-cli.json"; then
          grep -Fq "${package}/share/flclashx/lib/librust_api.so" "/proc/$pid/maps"
          colors=$(xwd -silent -id "$window" | magick xwd:- -format '%k' info:)
          if [ "$colors" -gt 64 ] && grep -Fqx 'Exec=/run/current-system/sw/bin/flclashx' \
            "$HOME/.config/autostart/FlClashX.desktop"; then
            exit 0
          fi
        fi
        sleep 1
      done
      echo "FlClashX did not finish initialization, draw a frame or register autostart" >&2
      exit 1
    '';
    boot.kernelModules = [ "tun" ];
    users.groups.client.gid = 1100;
    users.users = {
      alice = {
        isNormalUser = true;
        uid = 1200;
        group = "client";
      };
      # Same group, different UID. Socket permissions alone are insufficient.
      bob = {
        isNormalUser = true;
        uid = 1201;
        group = "client";
      };
    };
    programs.flclashx = {
      enable = true;
      user = "alice";
    };
  };

  testScript = ''
    machine.wait_for_unit("flclashx-helper.service")
    machine.wait_until_succeeds("test -S /run/flclashx/helper.sock")
    machine.succeed("test ! -e /opt/FlClashX")
    machine.succeed("test ! -e /etc/xdg/autostart/FlClashX.desktop")
    machine.succeed("stat -c '%u:%g:%a' /run/flclashx/helper.sock | grep -x 0:1100:660")
    probe = "python3 /etc/flclashx-probe.py ${package}/share/flclashx"
    machine.succeed(f"su -s /bin/sh bob -c '{probe} denied'")
    machine.wait_until_succeeds("ip route show default | grep -q default")
    machine.succeed(f"su -s /bin/sh alice -c '{probe} tun'")
    machine.succeed("systemctl restart flclashx-helper.service")
    machine.wait_until_succeeds(f"su -s /bin/sh alice -c '{probe} ping'")
    machine.succeed("loginctl enable-linger alice", "loginctl enable-linger bob")
    machine.wait_for_unit("user@1200.service")
    machine.wait_for_unit("user@1201.service")
    for user in ["alice", "bob"]:
        machine.succeed(f"su -l {user} -c 'bash /etc/flclashx-autostart-test.sh'")
    machine.succeed("su -l alice -c 'xvfb-run -a dbus-run-session -- bash /etc/flclashx-gui-test.sh'")
    machine.succeed("systemctl stop flclashx-helper.service")
    machine.succeed("test ! -e /run/flclashx/helper.sock")
  '';
}
