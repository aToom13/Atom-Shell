#!/usr/bin/env python3
"""Run: python3 utils/check_work_sessions.py. No user data is touched."""
import datetime as dt
import os
from pathlib import Path
import sqlite3
import tempfile
import time

from work_sessions import Journal


def run():
    with tempfile.TemporaryDirectory() as directory:
        path = Path(directory) / "journal.sqlite3"
        j = Journal(path, dt.datetime(2026, 11, 11, 13).timestamp(), 1000)
        day = dt.date.fromtimestamp(j.now).isoformat()

        def request(action="sync", **values):
            return j.request(dict(action=action, day=day, **values))

        def advance(seconds):
            while seconds:
                step = min(3, seconds)
                j.now += step
                j.mono += step
                seconds -= step
                request()

        def invalid(action, **values):
            try:
                request(action, **values)
            except (ValueError, sqlite3.IntegrityError):
                return
            raise AssertionError("Accepted invalid request: " + action)

        assert request()["sessions"] == []
        invalid("start", title=" ")
        invalid("start", title="Java", minutes=float("nan"))
        invalid("start", title="Java", mode="bad")
        invalid("settings", settings={"keepAwake": "yes"})
        invalid("unknown")
        state = request("start", title="Java")
        sid = state["active"]["id"]
        invalid("start", title="Duplicate")
        advance(3600)
        request("pause")
        advance(900)
        request("resume")
        advance(2700)
        state = request("finish")
        s = state["sessions"][0]
        assert s["started"] == dt.datetime(2026, 11, 11, 13).timestamp()
        assert s["ended"] == dt.datetime(2026, 11, 11, 15).timestamp()
        assert s["workSeconds"] == 6300 and state["total"] == 6300
        assert [(x["left"], x["right"]) for x in s["segments"]] == [(13, 14), (14.25, 15)]
        state = request("note", id="note1", session=sid, body="  ArrayList <T>\nTürkçe: ığüşöç\n")
        assert state["sessions"][0]["notes"][0]["body"] == "  ArrayList <T>\nTürkçe: ığüşöç\n"
        created = state["sessions"][0]["notes"][0]["created"]
        advance(3)
        state = request("note", id="note1", session=sid, body="Düzenlendi")
        assert len(state["sessions"][0]["notes"]) == 1
        assert state["sessions"][0]["notes"][0]["created"] == created
        invalid("note", id="bad", session="missing", body="hello")
        invalid("note", id="bad", session=sid, body="x" * 10001)
        request("rename", session=sid, title="Java sınavı")
        assert state["settings"]["showWorkTab"]
        request("settings", settings={"keepAwake": True, "showWorkTab": False})
        j.db.close()
        j = Journal(path, j.now, j.mono)
        state = request()
        assert state["settings"]["keepAwake"]
        assert not state["settings"]["showWorkTab"]
        assert request("settings", settings={"showWorkTab": True})["settings"]["showWorkTab"]
        assert state["sessions"][0]["title"] == "Java sınavı"
        assert state["sessions"][0]["notes"][0]["body"] == "Düzenlendi"

        request("start", title="Suspend")
        advance(12)
        j.now += 3600  # Linux monotonic excludes suspend.
        state = request()
        assert state["active"]["status"] == "paused"
        assert state["sessions"][0]["workSeconds"] == 12
        request("resume")
        advance(6)
        j.now += 90
        j.mono += 90  # Missing shell heartbeat is also a pause, never guessed work.
        state = request()
        assert state["active"]["status"] == "paused"
        assert state["sessions"][0]["workSeconds"] == 18
        request("finish")

        request("start", title="Focus", mode="focus", minutes=1)
        advance(63)
        state = request()
        assert state["active"] is None
        assert state["sessions"][0]["workSeconds"] == 60
        assert len(state["events"]) == 1
        ids = [event["id"] for event in state["events"]]
        assert request()["events"][0]["id"] == ids[0]
        request("ack", ids=ids)
        assert not request()["events"]

        request("start", title="Pomodoro", mode="pomodoro", minutes=1, rest=1)
        advance(60)
        assert request()["active"]["phase"] == "break"
        assert request()["active"]["status"] == "paused"
        request("resume")
        advance(60)
        state = request()
        assert state["active"]["phase"] == "work"
        assert state["sessions"][0]["workSeconds"] == 60
        assert state["sessions"][0]["breakSeconds"] == 60
        request("finish")

        state = request("tool_start", kind="timer", title="Çay", minutes=1)
        timer = state["tools"][0]["id"]
        advance(12)
        request("tool_pause", id=timer)
        advance(30)
        state = request("tool_resume", id=timer)
        assert state["tools"][0]["seconds"] == 48
        advance(48)
        assert next(t for t in request()["tools"] if t["id"] == timer)["status"] == "done"
        request("tool_remove", id=timer)
        state = request("tool_start", kind="stopwatch", title="Kronometre")
        stopwatch = state["tools"][0]["id"]
        advance(9)
        request("tool_pause", id=stopwatch)
        advance(9)
        assert request()["tools"][0]["seconds"] == 9
        request("tool_resume", id=stopwatch)
        advance(3)
        assert request()["tools"][0]["seconds"] == 12
        request("tool_remove", id=stopwatch)
        state = request("tool_start", kind="reminder", title="Toplantı", due=j.now + 60)
        reminder = state["tools"][0]["id"]
        invalid("tool_pause", id=reminder)
        invalid("tool_start", kind="reminder", title="Geçmiş", due=j.now - 1)
        j.now += 70
        j.mono += 70
        state = request()
        assert state["tools"][0]["status"] == "done"
        count = len(state["events"])
        assert len(request()["events"]) == count  # No repeated expiry event.
        j.db.close()

        midnight = dt.datetime(2026, 11, 12).timestamp()
        j = Journal(Path(directory) / "midnight.sqlite3", midnight - 60, 1000)
        day = "2026-11-11"
        request("start", title="Gece")
        advance(120)
        assert request()["total"] == 60
        state = j.request({"day": "2026-11-12"})
        assert state["total"] == 60
        assert state["sessions"][0]["segments"][0]["left"] == 0
        j.db.close()

        old_tz = os.environ.get("TZ")
        try:
            os.environ["TZ"] = "Europe/Tirane"
            time.tzset()
            date = dt.date(2026, 10, 25)
            start = dt.datetime.combine(date, dt.time()).timestamp()
            end = dt.datetime.combine(date + dt.timedelta(days=1), dt.time()).timestamp()
            assert end - start == 25 * 3600
            j = Journal(Path(directory) / "dst.sqlite3", start, 1000)
            j.request({"action": "start", "title": "DST"})
            # A completed persisted interval spanning a 25-hour local day.
            j.db.execute("UPDATE segments SET ended=?,wall=?,seconds=?", (end, end, end - start))
            j.db.execute("UPDATE sessions SET ended=?,status='finished'", (end,))
            j.db.commit()
            assert j.snapshot(date)["total"] == 25 * 3600
            j.db.close()
        finally:
            if old_tz is None:
                os.environ.pop("TZ", None)
            else:
                os.environ["TZ"] = old_tz
            time.tzset()
    print("WORK_CHECK_PASS: sessions, pause/resume, notes, persistence, validation, suspend, restart gaps, focus, pomodoro, tools, midnight, DST")


if __name__ == "__main__":
    run()
