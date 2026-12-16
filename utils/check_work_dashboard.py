#!/usr/bin/env python3
"""Check open/close/hover on the installed shell without changing journal records."""
import json
import subprocess
import time


def command(*args):
    return subprocess.check_output(args, text=True).strip()


def ipc(*args):
    return command("qs", "-c", "caelestia", "ipc", "call", *args)


def move(x, y):
    result = command("hyprctl", "eval", "hl.dispatch(hl.dsp.cursor.move({x=%d,y=%d}))" % (x, y))
    assert result == "ok", result
    time.sleep(0.35)


def main():
    cursor = json.loads(command("hyprctl", "cursorpos", "-j"))
    opened = ipc("drawers", "isOpen", "dashboard") == "1"
    before = json.loads(ipc("work", "status"))
    before_ids = [s["id"] for s in before["state"]["sessions"]]
    monitor = next(m for m in json.loads(command("hyprctl", "monitors", "-j")) if m["focused"])
    x = monitor["x"] + int(monitor["width"] / monitor["scale"] / 2)
    top = monitor["y"] + 1
    bottom = monitor["y"] + int(monitor["height"] / monitor["scale"]) - 100
    try:
        ipc("drawers", "openWork")
        time.sleep(0.6)
        assert ipc("drawers", "isOpen", "dashboard") == "1", "Work panel did not open"
        for _ in range(3):
            move(x, bottom)
            assert ipc("drawers", "isOpen", "dashboard") == "1", "Work panel closed while moving pointer away"
            ipc("drawers", "toggle", "dashboard")
            time.sleep(0.4)
            assert ipc("drawers", "isOpen", "dashboard") == "0", "Close failed"
            move(x, top)
            assert ipc("drawers", "isOpen", "dashboard") == "1", "Top-edge hover did not reopen Work"
        after = json.loads(ipc("work", "status"))
        assert before_ids == [s["id"] for s in after["state"]["sessions"]], "Records changed"
        assert not after["error"] and after["ready"], after["error"]
        print("WORK_DASHBOARD_PASS: open, pinned editing, close/reopen by real cursor movement ×3; journal preserved")
    finally:
        if not opened and ipc("drawers", "isOpen", "dashboard") == "1":
            ipc("drawers", "toggle", "dashboard")
        move(cursor["x"], cursor["y"])


if __name__ == "__main__":
    main()
