#!/usr/bin/env python3
"""Local work journal. JSON request on argv[1], JSON response on stdout."""
import datetime as dt
import json
import math
import os
from pathlib import Path
import sqlite3
import sys
import time
import uuid


DEFAULTS = {"muteNotifications": True, "muteToasts": True, "keepAwake": False,
            "remindersBypass": True, "showWorkTab": True}


def text(value, limit=200):
    if not isinstance(value, str) or not value.strip() or len(value) > limit:
        raise ValueError("Metin boş olamaz; en fazla %s karakter." % limit)
    return value.strip()


def number(value, low, high):
    if isinstance(value, bool) or not isinstance(value, (int, float)) or not math.isfinite(value) or not low <= value <= high:
        raise ValueError("Geçersiz süre veya saat.")
    return float(value)


class Journal:
    def __init__(self, path, wall=None, mono=None):
        self.now = time.time() if wall is None else wall
        self.mono = time.monotonic() if mono is None else mono
        self.db = sqlite3.connect(path, timeout=5)
        self.db.row_factory = sqlite3.Row
        self.db.execute("PRAGMA foreign_keys=ON")
        self.db.executescript("""
            CREATE TABLE IF NOT EXISTS sessions (
                id TEXT PRIMARY KEY, title TEXT NOT NULL, started REAL NOT NULL,
                ended REAL, status TEXT NOT NULL, mode TEXT NOT NULL,
                target REAL NOT NULL, rest REAL NOT NULL, phase TEXT NOT NULL,
                phase_seconds REAL NOT NULL DEFAULT 0, reason TEXT NOT NULL DEFAULT '');
            CREATE UNIQUE INDEX IF NOT EXISTS one_active_session ON sessions((1)) WHERE status != 'finished';
            CREATE TABLE IF NOT EXISTS segments (
                id INTEGER PRIMARY KEY, session TEXT NOT NULL REFERENCES sessions(id),
                kind TEXT NOT NULL, started REAL NOT NULL, ended REAL,
                seconds REAL NOT NULL DEFAULT 0, wall REAL NOT NULL, mono REAL NOT NULL);
            CREATE TABLE IF NOT EXISTS notes (
                id TEXT PRIMARY KEY, session TEXT NOT NULL REFERENCES sessions(id),
                created REAL NOT NULL, body TEXT NOT NULL);
            CREATE TABLE IF NOT EXISTS tools (
                id TEXT PRIMARY KEY, kind TEXT NOT NULL, title TEXT NOT NULL,
                status TEXT NOT NULL, seconds REAL NOT NULL DEFAULT 0,
                due REAL, wall REAL NOT NULL, mono REAL NOT NULL);
            CREATE TABLE IF NOT EXISTS settings (key TEXT PRIMARY KEY, value TEXT NOT NULL);
            CREATE TABLE IF NOT EXISTS events (
                id TEXT PRIMARY KEY, message TEXT NOT NULL, created REAL NOT NULL);
        """)

    def event(self, message):
        self.db.execute("INSERT INTO events VALUES(?,?,?)", (uuid.uuid4().hex, message, self.now))

    def active(self):
        return self.db.execute("SELECT * FROM sessions WHERE status!='finished'").fetchone()

    def open_segment(self, session, kind):
        self.db.execute("INSERT INTO segments(session,kind,started,wall,mono) VALUES(?,?,?,?,?)",
                        (session, kind, self.now, self.now, self.mono))

    def advance(self):
        """Checkpoint monotonic time; a suspend, reboot or missing shell pauses work."""
        session = self.active()
        if session and session["status"] == "running":
            segment = self.db.execute("SELECT * FROM segments WHERE session=? AND ended IS NULL", (session["id"],)).fetchone()
            if segment:
                elapsed = self.mono - segment["mono"]
                wall_delta = self.now - segment["wall"]
                interrupted = elapsed < 0 or elapsed > 20 or abs(wall_delta - elapsed) > 2
                if interrupted:
                    self.db.execute("UPDATE segments SET ended=wall WHERE id=?", (segment["id"],))
                    self.db.execute("UPDATE sessions SET status='paused',reason=? WHERE id=?",
                                    ("Uyku veya kesinti algılandı; süre duraklatıldı.", session["id"]))
                else:
                    elapsed = max(0, elapsed)
                    phase_seconds = session["phase_seconds"] + elapsed
                    limit = session["rest"] if session["phase"] == "break" else session["target"]
                    reached = session["mode"] != "free" and phase_seconds >= limit
                    counted = max(0, limit - session["phase_seconds"]) if reached else elapsed
                    endpoint = self.now - elapsed + counted
                    self.db.execute("UPDATE segments SET seconds=seconds+?,wall=?,mono=? WHERE id=?",
                                    (counted, endpoint if reached else self.now, self.mono, segment["id"]))
                    self.db.execute("UPDATE sessions SET phase_seconds=? WHERE id=?", (phase_seconds, session["id"]))
                    if reached:
                        self.db.execute("UPDATE segments SET ended=wall WHERE id=?", (segment["id"],))
                        if session["mode"] == "focus":
                            self.db.execute("UPDATE sessions SET status='finished',ended=? WHERE id=?", (endpoint, session["id"]))
                            self.event(session["title"] + " · Hedef süre tamamlandı.")
                        else:
                            phase = "work" if session["phase"] == "break" else "break"
                            self.db.execute("UPDATE sessions SET status='paused',phase=?,phase_seconds=0,reason=? WHERE id=?",
                                            (phase, "Mola bitti; çalışmaya hazırsın." if phase == "work" else "Odak tamamlandı; mola zamanı.", session["id"]))
                            self.event(session["title"] + (" · Mola tamamlandı." if phase == "work" else " · Mola zamanı."))
        for tool in self.db.execute("SELECT * FROM tools WHERE status='running'").fetchall():
            if tool["kind"] == "stopwatch":
                elapsed = self.mono - tool["mono"]
                interrupted = elapsed < 0 or elapsed > 20 or abs(self.now - tool["wall"] - elapsed) > 2
                self.db.execute("UPDATE tools SET seconds=seconds+?,wall=?,mono=?,status=? WHERE id=?",
                                (0 if interrupted else max(0, elapsed), self.now, self.mono,
                                 "paused" if interrupted else "running", tool["id"]))
            elif tool["due"] <= self.now:
                self.db.execute("UPDATE tools SET status='done',seconds=0 WHERE id=?", (tool["id"],))
                self.event(tool["title"] + " · Süre doldu.")

    def request(self, request):
        if not isinstance(request, dict):
            raise ValueError("Geçersiz istek.")
        action = request.get("action", "sync")
        day = request.get("day", dt.date.fromtimestamp(self.now).isoformat())
        date = dt.date.fromisoformat(day)
        if date.isoformat() != day:
            raise ValueError("Geçersiz tarih.")
        with self.db:
            self.advance()
            self.mutate(action, request)
        return self.snapshot(date)

    def mutate(self, action, r):
        s = self.active()
        if action == "sync":
            return
        if action == "start":
            if s:
                raise ValueError("Önce mevcut oturumu bitir.")
            title = text(r.get("title"))
            mode = r.get("mode", "free")
            if mode not in ("free", "focus", "pomodoro"):
                raise ValueError("Geçersiz çalışma türü.")
            target = number(r.get("minutes", 25), 1, 1440) * 60
            rest = number(r.get("rest", 5), 1, 120) * 60
            sid = uuid.uuid4().hex
            self.db.execute("INSERT INTO sessions(id,title,started,status,mode,target,rest,phase) VALUES(?,?,?,'running',?,?,?,'work')",
                            (sid, title, self.now, mode, target, rest))
            self.open_segment(sid, "work")
        elif action in ("pause", "resume", "finish"):
            if not s:
                raise ValueError("Aktif oturum yok.")
            if action == "resume":
                if s["status"] != "paused":
                    raise ValueError("Oturum zaten çalışıyor.")
                self.db.execute("UPDATE sessions SET status='running',reason='' WHERE id=?", (s["id"],))
                self.open_segment(s["id"], s["phase"])
            else:
                self.db.execute("UPDATE segments SET ended=wall WHERE session=? AND ended IS NULL", (s["id"],))
                self.db.execute("UPDATE sessions SET status=?,ended=?,reason='' WHERE id=?",
                                ("finished" if action == "finish" else "paused", self.now if action == "finish" else None, s["id"]))
        elif action == "note":
            sid = text(r.get("session"), 64)
            if not self.db.execute("SELECT 1 FROM sessions WHERE id=?", (sid,)).fetchone():
                raise ValueError("Oturum bulunamadı.")
            nid = text(r.get("id"), 64)
            body = r.get("body")
            text(body, 10000)
            existing = self.db.execute("SELECT session FROM notes WHERE id=?", (nid,)).fetchone()
            if existing and existing[0] != sid:
                raise ValueError("Not başka oturuma ait.")
            self.db.execute("INSERT INTO notes VALUES(?,?,?,?) ON CONFLICT(id) DO UPDATE SET body=excluded.body",
                            (nid, sid, self.now, body))
        elif action == "rename":
            title = text(r.get("title"))
            cursor = self.db.execute("UPDATE sessions SET title=? WHERE id=?", (title, text(r.get("session"), 64)))
            if not cursor.rowcount:
                raise ValueError("Oturum bulunamadı.")
        elif action == "settings":
            settings = r.get("settings")
            if not isinstance(settings, dict) or any(k not in DEFAULTS or not isinstance(v, bool) for k, v in settings.items()):
                raise ValueError("Geçersiz ayar.")
            for key, value in settings.items():
                self.db.execute("INSERT OR REPLACE INTO settings VALUES(?,?)", (key, json.dumps(value)))
        elif action == "tool_start":
            kind = r.get("kind")
            if kind not in ("timer", "stopwatch", "reminder"):
                raise ValueError("Geçersiz zaman aracı.")
            title = text(r.get("title"))
            seconds = number(r.get("minutes", 5), 1, 1440) * 60 if kind == "timer" else 0
            due = number(r.get("due"), self.now + 1, self.now + 366 * 86400) if kind == "reminder" else self.now + seconds if kind == "timer" else None
            if self.db.execute("SELECT count(*) FROM tools WHERE status!='done'").fetchone()[0] >= 30:
                raise ValueError("En fazla 30 zaman aracı kullanılabilir.")
            self.db.execute("INSERT INTO tools VALUES(?,?,?,'running',?,?,?,?)",
                            (uuid.uuid4().hex, kind, title, seconds, due, self.now, self.mono))
        elif action in ("tool_pause", "tool_resume", "tool_remove"):
            tool = self.db.execute("SELECT * FROM tools WHERE id=?", (text(r.get("id"), 64),)).fetchone()
            if not tool:
                raise ValueError("Zaman aracı bulunamadı.")
            if action == "tool_remove":
                self.db.execute("DELETE FROM tools WHERE id=?", (tool["id"],))
            else:
                if tool["kind"] == "reminder" or tool["status"] != ("running" if action == "tool_pause" else "paused"):
                    raise ValueError("Bu araç duraklatılamaz veya sürdürülemez.")
                seconds = max(0, tool["due"] - self.now) if tool["kind"] == "timer" and action == "tool_pause" else tool["seconds"]
                due = self.now + seconds if tool["kind"] == "timer" and action == "tool_resume" else tool["due"]
                self.db.execute("UPDATE tools SET status=?,seconds=?,due=?,wall=?,mono=? WHERE id=?",
                                ("paused" if action == "tool_pause" else "running", seconds, due, self.now, self.mono, tool["id"]))
        elif action == "ack":
            ids = r.get("ids")
            if not isinstance(ids, list) or len(ids) > 100 or any(not isinstance(i, str) for i in ids):
                raise ValueError("Geçersiz bildirim.")
            self.db.executemany("DELETE FROM events WHERE id=?", [(i,) for i in ids])
        else:
            raise ValueError("Bilinmeyen işlem.")

    def snapshot(self, date):
        # Local midnights, rather than +86400, preserve DST days and midnight splits.
        start = dt.datetime.combine(date, dt.time()).timestamp()
        end = dt.datetime.combine(date + dt.timedelta(days=1), dt.time()).timestamp()
        sessions = []
        total = 0
        for row in self.db.execute("SELECT * FROM sessions WHERE started<? AND (ended IS NULL OR ended>=?) ORDER BY started DESC", (end, start)):
            s = dict(row)
            segments = []
            day_seconds = 0
            work_seconds = 0
            break_seconds = 0
            for row_segment in self.db.execute("SELECT * FROM segments WHERE session=? ORDER BY started", (s["id"],)):
                segment = dict(row_segment)
                endpoint = segment["ended"] if segment["ended"] is not None else segment["wall"]
                duration = max(0, endpoint - segment["started"])
                clipped = max(0, min(endpoint, end) - max(segment["started"], start))
                counted = segment["seconds"] * clipped / duration if duration else 0
                if segment["kind"] == "work":
                    work_seconds += segment["seconds"]
                    day_seconds += counted
                else:
                    break_seconds += segment["seconds"]
                if endpoint >= start and segment["started"] < end:
                    segment["left"] = self.hour(max(start, segment["started"]))
                    segment["right"] = 24 if endpoint >= end else self.hour(endpoint)
                    segments.append(segment)
            s.update(segments=segments, notes=[dict(n) for n in self.db.execute("SELECT * FROM notes WHERE session=? ORDER BY created", (s["id"],))],
                     workSeconds=work_seconds, breakSeconds=break_seconds, daySeconds=day_seconds)
            sessions.append(s)
            total += day_seconds
        settings = DEFAULTS | {r["key"]: json.loads(r["value"]) for r in self.db.execute("SELECT * FROM settings")}
        return {"ok": True, "now": self.now, "day": date.isoformat(), "total": total,
                "sessions": sessions, "active": dict(self.active()) if self.active() else None,
                "tools": [dict(r) for r in self.db.execute("SELECT * FROM tools ORDER BY wall DESC")],
                "settings": settings, "events": [dict(r) for r in self.db.execute("SELECT * FROM events ORDER BY created LIMIT 100")]}

    @staticmethod
    def hour(timestamp):
        value = dt.datetime.fromtimestamp(timestamp)
        return value.hour + value.minute / 60 + value.second / 3600


def main():
    journal = None
    try:
        state = Path(os.environ.get("XDG_STATE_HOME", Path.home() / ".local/state")) / "caelestia"
        state.mkdir(parents=True, exist_ok=True)
        path = state / "work.sqlite3"
        # Private journal, including notes. Never inherit a permissive process umask.
        os.umask(0o077)
        journal = Journal(path)
        os.chmod(path, 0o600)
        request = json.loads(sys.argv[1]) if len(sys.argv) == 2 else {}
        print(json.dumps(journal.request(request), ensure_ascii=False, allow_nan=False))
    except (ValueError, TypeError, KeyError, sqlite3.Error, OSError) as error:
        print(json.dumps({"ok": False, "error": str(error)}, ensure_ascii=False))
        return 1
    finally:
        if journal:
            journal.db.close()
    return 0


if __name__ == "__main__":
    sys.exit(main())
