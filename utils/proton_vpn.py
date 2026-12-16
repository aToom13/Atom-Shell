#!/usr/bin/env python3
"""Read Proton tunnel state confirmed by NetworkManager."""
import argparse
import json
import subprocess
import sys


def status(state="disconnected", reason="", server=""):
    return dict(connected=state == "connected", state=state, reason=reason,
                authUrl="", server=server)


def tunnel_status(output):
    for line in output.splitlines():
        fields = line.rsplit(":", 2)
        if len(fields) != 3:
            continue
        name, device, state = fields
        # Exclude Proton's dummy kill-switch / IPv6-leak-protection connections.
        if name.startswith("ProtonVPN ") and device == "proton0":
            return status({"activated": "connected", "activating": "connecting",
                           "deactivating": "disconnecting"}.get(state, "disconnected"),
                          server=name.removeprefix("ProtonVPN "))
    return status()



def read_status():
    output = subprocess.run(["nmcli", "-t", "--escape", "no", "-f", "NAME,DEVICE,STATE",
                             "connection", "show", "--active"],
                            capture_output=True, text=True, timeout=5, check=True).stdout
    return tunnel_status(output)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("status",))
    parser.parse_args()
    try:
        result = read_status()
    except (OSError, subprocess.SubprocessError) as error:
        result = status("error", f"Proton VPN status unavailable: {type(error).__name__}")
    print(json.dumps(result))
    return int(result["state"] == "error")


if __name__ == "__main__":
    sys.exit(main())
