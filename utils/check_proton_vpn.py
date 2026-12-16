#!/usr/bin/env python3
"""Offline checks for confirmed Proton tunnel state; no connection changes."""
from unittest.mock import Mock, patch
import subprocess
import proton_vpn as vpn

assert not vpn.tunnel_status("pvpn-killswitch:pvpnksintrf0:activated")["connected"]
assert vpn.tunnel_status("ProtonVPN NL#1:proton0:activated")["server"] == "NL#1"
assert vpn.tunnel_status("ProtonVPN NL#1:proton0:activating")["state"] == "connecting"
assert vpn.tunnel_status("ProtonVPN NL#1:proton0:deactivating")["state"] == "disconnecting"
assert not vpn.tunnel_status("ProtonVPN NL#1:wlan0:activated")["connected"]
with patch.object(vpn.subprocess, "run", return_value=Mock(stdout="")) as run:
    assert vpn.read_status()["state"] == "disconnected"
    assert run.call_args.args[0][-2:] == ["show", "--active"]
with patch.object(vpn.subprocess, "run", return_value=Mock(stdout="ProtonVPN JP#2:proton0:activated")):
    assert vpn.read_status()["server"] == "JP#2"
with patch.object(vpn.sys, "argv", ["proton_vpn.py", "status"]), \
        patch.object(vpn, "read_status", side_effect=subprocess.TimeoutExpired("nmcli", 5)), \
        patch("builtins.print") as output:
    assert vpn.main() == 1
    assert "status unavailable" in output.call_args.args[0]
print("PROTON_VPN_PASS")
