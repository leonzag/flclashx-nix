"""Exercise the release binaries on a disposable NixOS test machine."""

import http.client
import json
import os
from pathlib import Path
import socket
import struct
import subprocess
import sys
import tempfile


bundle = Path(sys.argv[1])
mode = sys.argv[2]
digest = json.loads((bundle / "manifest.json").read_text())["coreSha256"]


def helper(path, body=None, expected=200):
    with socket.socket(socket.AF_UNIX) as sock:
        sock.settimeout(10)
        sock.connect("/run/flclashx/helper.sock")
        client = http.client.HTTPConnection("localhost")
        client.sock = sock
        if body is None:
            client.request("GET", path)
        else:
            client.request("POST", path, json.dumps(body), {"Content-Type": "application/json"})
        response = client.getresponse()
        data = response.read().decode()
        assert response.status == expected, (response.status, data)
        if path.startswith("/ping"):
            assert response.headers["x-flclashx-helper-protocol"] == "6"
        return data


def call(stream, method, arguments=None):
    # Core IPC uses little-endian length-prefixed JSON. Skip unsolicited events.
    data = json.dumps({"id": method, "method": method, "arguments": arguments}).encode()
    stream.write(struct.pack("<I", len(data)) + data)
    stream.flush()
    while True:
        (size,) = struct.unpack("<I", stream.read(4))
        response = json.loads(stream.read(size))
        if response.get("id") == method:
            assert "error" not in response, response
            return response["result"]


def exercise_tun(home):
    # No external profile or default route. Only the guest can see this TUN.
    (home / "config.yaml").write_text("""
mode: direct
hosts:
  flclashx.test: 192.0.2.123
dns:
  enable: true
  use-hosts: true
  enhanced-mode: redir-host
  fake-ip-range: 198.18.0.1/16
tun:
  enable: true
  device: FlClashX
  stack: system
  auto-route: false
  dns-hijack: ["any:53"]
""")
    session = {"sessionId": os.urandom(16).hex()}
    address = f"/tmp/FlClashSocket_{os.getpid()}.sock"
    with socket.socket(socket.AF_UNIX) as listener:
        listener.settimeout(15)
        listener.bind(address)
        listener.listen()
        try:
            started = json.loads(helper("/start", dict(session, address=address)))
            conn, _ = listener.accept()
            with conn, conn.makefile("rwb") as stream:
                conn.settimeout(15)
                assert started["sessionId"] == session["sessionId"]
                assert call(stream, "initClash", {"home-dir": str(home), "version": 1})
                print("Mihomo", call(stream, "getCoreVersion"))
                error = call(stream, "setupConfig", {})
                assert not error, error
                for _ in range(2):
                    assert call(stream, "startListener")
                    assert not call(stream, "getTunFailed")
                    assert Path("/sys/class/net/FlClashX/tun_flags").exists()
                    # The peer address is on the TUN subnet. The answer comes
                    # from the guest profile, without an external DNS server.
                    answer = subprocess.check_output(
                        ["dig", "+short", "+time=2", "+tries=2", "@198.18.0.2", "flclashx.test", "A"],
                        text=True,
                    )
                    assert answer.strip() == "192.0.2.123", answer
                    assert call(stream, "stopListener")
                    assert not Path("/sys/class/net/FlClashX").exists()
                helper("/stop", session)
        finally:
            os.unlink(address)


ping = f"/ping?coreSha256={digest}"
if mode == "denied":
    try:
        helper(ping)
    except (ConnectionError, http.client.RemoteDisconnected):
        pass
    else:
        raise AssertionError("Helper accepted a client with the wrong UID")
else:
    assert helper(ping) == str(bundle / "FlClashXHelperService")
    if mode == "tun":
        helper("/ping?coreSha256=" + "0" * 64, expected=409)
        with tempfile.TemporaryDirectory() as home:
            exercise_tun(Path(home))
