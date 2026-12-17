#!/usr/bin/env python3
"""Exercise clipboard records with a temporary history and a fake wl-copy."""
from io import BytesIO
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile

from PIL import Image, ImageDraw, ImageFont


with tempfile.TemporaryDirectory(prefix="check-clipboard-") as folder:
    temp = Path(folder)
    bin_dir = temp / "bin"
    bin_dir.mkdir()
    env = os.environ | {
        "XDG_CACHE_HOME": folder, "XDG_STATE_HOME": folder, "XDG_RUNTIME_DIR": folder,
        "PATH": f"{bin_dir}:{os.environ['PATH']}", "CLIPBOARD_TEST_DIR": folder,
    }

    def command(name, *args, data=None):
        result = subprocess.run([name, *args], input=data, capture_output=True, env=env)
        assert result.returncode == 0, result.stderr.decode(errors="replace")
        return result.stdout

    def panel(*args):
        return command(sys.executable, str(Path(__file__).with_name("clipboard.py")), *args)

    def stub(name, content):
        path = bin_dir / name
        path.write_text("#!/bin/sh\n" + content)
        path.chmod(0o700)

    stub("wl-copy", 'printf "%s" "$2" > "$CLIPBOARD_TEST_DIR/mime"\ncat > "$CLIPBOARD_TEST_DIR/copied"\n')
    stub("atomshell", "exit 1\n")
    stub("pkill", "exit 1\n")
    stub("fuzzel", "cat > \"$CLIPBOARD_TEST_DIR/menu\"\nprintf '2\\0'\n")
    sample = "İlk satır\n  Girintili\tTürkçe\n".encode()
    command("cliphist", "store", data=sample)
    command("cliphist", "store", data=b"https://example.org/")
    png = BytesIO()
    image = Image.new("RGB", (780, 185), "white")
    font = command("fc-match", "sans", "-f", "%{file}").decode()
    ImageDraw.Draw(image).text((28, 40), "Türkçe pano denemesi", font=ImageFont.truetype(font, 54), fill="black")
    image.save(png, format="PNG")
    command("cliphist", "store", data=png.getvalue())
    records = json.loads(panel("list"))
    assert [row["kind"] for row in records] == ["image", "link", "text"]
    picture, link, text = [row["id"] for row in records]
    assert json.loads(panel("preview", picture))["image"].startswith("data:image/png;base64,")
    assert json.loads(panel("preview", text))["text"].encode() == sample
    panel("toggle")
    assert (temp / "copied").read_bytes() == sample
    assert not (temp / "menu").read_bytes().startswith(b"3\t")
    panel("copy", picture)
    assert (temp / "mime").read_text() == "image/png"
    assert (temp / "copied").read_bytes() == png.getvalue()
    env["XDG_CONFIG_HOME"] = folder
    missing = subprocess.run([sys.executable, str(Path(__file__).with_name("clipboard.py")), "ocr", picture],
                             env=env, capture_output=True)
    assert missing.returncode == 1 and b"screen-ocr.py" in missing.stderr
    panel("copy", text)
    assert (temp / "copied").read_bytes() == sample
    env["XDG_CONFIG_HOME"] = str(Path(__file__).resolve().parents[1] / "config")
    panel("ocr", picture)
    assert "Türkçe pano denemesi" in (temp / "copied").read_text()
    stub("wl-paste", 'if [ "$1" = --list-types ]; then echo image/png; else printf png; fi\n')
    stub("gio", 'test -s "$3"\n')
    previews = temp / "atomshell-previews"
    previews.mkdir()
    stale = previews / "caelestia-clipboard-stale.png"
    stale.touch()
    os.utime(stale, (1, 1))
    command(sys.executable, str(Path(__file__).with_name("open_clipboard_image.py")))
    assert not stale.exists() and len(list(previews.iterdir())) == 1
    saved = json.loads(panel("pin", text))["id"]
    panel("delete", text)
    assert [r["id"] for r in json.loads(panel("list"))] == [saved, picture, link]
    panel("copy", saved)
    assert (temp / "copied").read_bytes() == sample
    panel("pin", saved)
    assert [r["id"] for r in json.loads(panel("list"))] == [picture, link]
    assert (temp / "atomshell/clipboard/pins.sqlite").stat().st_mode & 0o777 == 0o600
    print("PASS: Fuzzel, exact clipboard bytes, typed images, OCR, history deletion, persistent pins")
