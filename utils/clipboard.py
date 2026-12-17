#!/usr/bin/env python3
"""Atom Shell clipboard history, pinned records and Fuzzel fallback."""
import base64
from contextlib import closing
import fcntl
import hashlib
from io import BytesIO
import json
import os
from pathlib import Path
import re
import sqlite3
import subprocess
import sys
import tempfile

from PIL import Image, ImageOps


HOME = Path.home()
RUNTIME = Path(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}"))
STATE = Path(os.environ.get("XDG_STATE_HOME", HOME / ".local/state")) / "atomshell/clipboard"
SCRIPTS = Path(os.environ.get("XDG_CONFIG_HOME", HOME / ".config")) / "hypr/scripts"
FUZZEL = "--namespace=atomshell-clipboard"
TEXT_MIME = "text/plain;charset=utf-8"
LINK = re.compile(r"https?://[^\s]+", re.IGNORECASE)
BINARY = re.compile(r"\[\[ binary data \d+ [^ ]+(?: (.*?))? \]\]")
IMAGE_INFO = re.compile(r"(\S+) (\d+x\d+)")


def run(*args, data=None, timeout=8):
    return subprocess.run(args, input=data, capture_output=True, check=True, timeout=timeout).stdout


def describe(key, text, pinned=False):
    binary = BINARY.fullmatch(text)
    image = IMAGE_INFO.fullmatch(binary[1] or "") if binary else None
    if image:
        return dict(id=key, title=f"{image[1].upper()} · {image[2].replace('x', ' × ')}", kind="image", pinned=pinned)
    kind = "file" if binary else "link" if LINK.fullmatch(text.strip()) else "text"
    return dict(id=key, title=text if not binary else "İkili kayıt", kind=kind, pinned=pinned)


def history():
    for row in run("cliphist", "-preview-width", "360", "list").split(b"\n"):
        key, tab, raw = row.partition(b"\t")
        if not tab or not key.isdigit():
            continue
        key = "h:" + key.decode()
        text = raw.decode(errors="replace")
        if b"\0" in raw or not valid_utf8(raw) or text.lstrip().startswith("<svg"):
            # cliphist prints some formats, including WebP and AVIF, as raw previews.
            try:
                _, mime = record(key)
            except subprocess.CalledProcessError:
                continue
            if mime.startswith("image/"):
                yield dict(id=key, title=mime.split("/", 1)[1].upper(), kind="image", pinned=False)
                continue
            if not mime.startswith("text/"):
                yield dict(id=key, title="İkili kayıt", kind="file", pinned=False)
                continue
        yield describe(key, text.replace("\0", "�"))


def pins():
    STATE.mkdir(mode=0o700, parents=True, exist_ok=True)
    db = sqlite3.connect(STATE / "pins.sqlite", timeout=5)
    db.execute("CREATE TABLE IF NOT EXISTS pins (digest TEXT UNIQUE, title TEXT, kind TEXT, mime TEXT, data BLOB)")
    return db


def records():
    with closing(pins()) as db:
        saved = [dict(id=f"p:{key}", title=title, kind=kind, pinned=True) for key, title, kind in
                 db.execute("SELECT digest, title, kind FROM pins ORDER BY rowid DESC")]
    return saved + list(history())


def record(key):
    if re.fullmatch(r"h:[0-9]+", key):
        data = run("cliphist", "decode", key[2:])
        mime = run("file", "--brief", "--mime-type", "-", data=data).decode().strip()
        if not mime.startswith("image/") and (mime.startswith("text/") or (b"\0" not in data and valid_utf8(data))):
            mime = TEXT_MIME
        return data, mime
    if re.fullmatch(r"p:[a-f0-9]{64}", key):
        with closing(pins()) as db:
            row = db.execute("SELECT data, mime FROM pins WHERE digest=?", (key[2:],)).fetchone()
        if row:
            return row
    raise ValueError("Pano kaydı artık burada değil.")


def valid_utf8(data):
    try:
        data.decode()
        return True
    except UnicodeError:
        return False


def preview(key):
    data, mime = record(key)
    with closing(pins()) as db:
        pinned = db.execute("SELECT 1 FROM pins WHERE digest=?", (hashlib.sha256(data).hexdigest(),)).fetchone() is not None
    if mime.startswith("text/"):
        return dict(text=data.decode(errors="replace"), pinned=pinned)
    if mime.startswith("image/"):
        try:
            output = BytesIO()
            with Image.open(BytesIO(data)) as image:
                image.thumbnail((760, 560))
                ImageOps.exif_transpose(image).convert("RGBA").save(output, format="PNG")
            return dict(image="data:image/png;base64," + base64.b64encode(output.getvalue()).decode(), pinned=pinned)
        except (OSError, ValueError, Image.DecompressionBombError):
            pass
    return dict(pinned=pinned)


def pin(key):
    data, mime = record(key)
    digest = hashlib.sha256(data).hexdigest()
    with closing(pins()) as db, db:
        if db.execute("DELETE FROM pins WHERE digest=?", (digest,)).rowcount:
            return dict(id=key if key.startswith("h:") else "")
        item = next((item for item in history() if item["id"] == key), None)
        if not item:
            raise ValueError("Pano kaydı artık burada değil.")
        db.execute("INSERT INTO pins VALUES (?, ?, ?, ?, ?)", (digest, item["title"], item["kind"], mime, data))
    return dict(id=f"p:{digest}")


def delete(key):
    if re.fullmatch(r"h:[0-9]+", key):
        run("cliphist", "delete", data=key[2:].encode())
    elif re.fullmatch(r"p:[a-f0-9]{64}", key):
        with closing(pins()) as db, db:
            db.execute("DELETE FROM pins WHERE digest=?", (key[2:],))
    else:
        raise ValueError("Geçersiz pano kaydı.")


def copy(data, mime):
    subprocess.run(["wl-copy", "--type", mime], input=data, stdout=subprocess.DEVNULL,
                   stderr=subprocess.DEVNULL, check=True, timeout=8)


def ocr(key):
    helper = SCRIPTS / "screen-ocr.py"
    if not helper.is_file():
        raise ValueError("OCR yardımcısı kurulu değil (screen-ocr.py).")
    data, mime = record(key)
    if not mime.startswith("image/"):
        raise ValueError("Bu kayıt bir görsel değil.")
    with tempfile.TemporaryDirectory(prefix="clipboard-ocr-", dir=RUNTIME) as folder:
        path = Path(folder) / "image.png"
        with Image.open(BytesIO(data)) as image:
            ImageOps.exif_transpose(image).convert("RGB").save(path)
        result = run(sys.executable, str(helper), str(path), timeout=65)
    if not result.strip():
        raise ValueError("Görselde metin bulunamadı.")
    copy(result, TEXT_MIME)


def fuzzel():
    with (RUNTIME / "atomshell-clipboard.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        cancelled = subprocess.run(["pkill", "-u", str(os.getuid()), "-f", rf"^fuzzel {FUZZEL}( |$)"])
        if cancelled.returncode == 0:
            return
        items = list(history())
        if not items:
            run("notify-send", "Pano geçmişi boş")
            return
        payload = "\0".join(item["title"].replace("\0", "�") for item in items).encode() + b"\0"
        menu = subprocess.Popen(["fuzzel", FUZZEL, "--dmenu0", "--index", "--only-match", "--width=76",
                                 "--lines=14", "--prompt=Pano › ", "--placeholder=Panoda ara…"],
                                stdin=subprocess.PIPE, stdout=subprocess.PIPE)
    choice, _ = menu.communicate(payload)
    choice = choice.rstrip(b"\0\r\n")
    if menu.returncode == 0 and choice.isdigit() and int(choice) < len(items):
        copy(*record(items[int(choice)]["id"]))


def main(action, *args):
    if action == "toggle":
        try:
            if run("atomshell", "ipc", "call", "clipboard", "toggle", timeout=3).strip() == b"true":
                return
        except (OSError, subprocess.SubprocessError):
            pass
        fuzzel()
        return
    if action == "copy":
        copy(*record(args[0]))
        return
    handlers = {"list": records, "preview": preview, "pin": pin, "delete": delete, "ocr": ocr, "fuzzel": fuzzel}
    result = handlers[action](*args)
    if result is not None:
        print(json.dumps(result, ensure_ascii=True))


if __name__ == "__main__":
    os.umask(0o077)
    try:
        main(*sys.argv[1:])
    except (OSError, ValueError, TypeError, KeyError, IndexError, sqlite3.Error, subprocess.SubprocessError,
            Image.DecompressionBombError) as error:
        message = str(error) if isinstance(error, ValueError) else "Pano işlemi tamamlanamadı."
        print(message, file=sys.stderr)
        if len(sys.argv) > 1 and sys.argv[1] in ("toggle", "fuzzel"):
            subprocess.run(["notify-send", "Pano", message])
        sys.exit(1)
