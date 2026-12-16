#!/usr/bin/env python3
"""Isolated end-to-end default application checks; no real defaults are changed."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
from unittest.mock import patch
import default_apps as apps

with tempfile.TemporaryDirectory(prefix="default-apps-check-") as temporary:
    base = Path(temporary)
    config, data = base / "config", base / "data"
    applications = data / "applications"
    applications.mkdir(parents=True)
    for identifier, command, types, categories in [
        ("files.desktop", "/usr/bin/true %U", "inode/directory;", "FileManager;"),
        ("terminal.desktop", "/usr/bin/true", "", "TerminalEmulator;"),
        ("media.desktop", "/usr/bin/true %U", "video/mp4;video/quicktime;audio/opus;audio/wav;application/xspf+xml;", "AudioVideo;Player;"),
        ("images.desktop", "/usr/bin/true %U", "image/tiff;image/svg+xml;", "Graphics;"),
        ("browser.desktop", "/usr/bin/true %U", "x-scheme-handler/http;", "WebBrowser;"),
    ]:
        (applications / identifier).write_text(f"[Desktop Entry]\nType=Application\nName={identifier}\nExec={command}\nMimeType={types}\nCategories={categories}\n")
    env = dict(os.environ, HOME=str(base), XDG_CONFIG_HOME=str(config), XDG_DATA_HOME=str(data),
               XDG_DATA_DIRS=str(base / "empty"), XDG_CONFIG_DIRS=str(base / "empty"),
               XDG_CURRENT_DESKTOP="Hyprland", DE="generic")
    with patch.dict(os.environ, env, clear=True):
        shell = config / "caelestia/shell.json"
        shell.parent.mkdir(parents=True)
        original = {"general": {"apps": {"terminal": ["old-terminal"]}}, "appearance": {"font": {"scale": 1.25}}}
        shell.write_text(json.dumps(original))
        apps.set_default("File manager", "files.desktop", '["/usr/bin/true"]')
        assert apps.query("File manager")["current"] == "files.desktop"
        assert apps.run("xdg-mime", "query", "default", "application/x-directory").strip() == "files.desktop"
        assert apps.command_for("File manager") == ["/usr/bin/true"]
        assert json.loads(shell.read_text())["appearance"] == original["appearance"]
        assert apps.launch_command("File manager", ["/tmp/a b;$(touch never)"]) == ["gtk-launch", "--", "files.desktop", "/tmp/a b;$(touch never)"]
        apps.set_default("Terminal", "terminal.desktop", '["/usr/bin/true"]')
        assert apps.terminal_command(["printf", "a b"]) == ["/usr/bin/true", "-e", "printf", "a b"]
        state = json.loads(shell.read_text())
        state["general"]["apps"]["terminal"] = ["gnome-terminal"]
        shell.write_text(json.dumps(state))
        assert apps.terminal_command(["printf", "a b"]) == ["gnome-terminal", "--", "printf", "a b"]
        apps.set_default("Media playback", "media.desktop")
        for mime in ("video/quicktime", "audio/opus", "audio/wav", "application/xspf+xml"):
            assert apps.run("xdg-mime", "query", "default", mime).strip() == "media.desktop", mime
        apps.set_default("Images", "images.desktop")
        assert apps.run("xdg-mime", "query", "default", "image/tiff").strip() == "images.desktop"
        assert apps.candidates("File manager") == ["files.desktop"]
        assert apps.candidates("Terminal") == ["terminal.desktop"]
        assert "files.desktop" not in apps.candidates("Media playback")
        apps.set_default("inode/directory", "files.desktop", '["/usr/bin/false"]')
        assert apps.command_for("File manager") == ["/usr/bin/false"]
        before = (config / "mimeapps.list").read_bytes(), shell.read_bytes()
        for key, identifier, command in [
            ("File manager", "../escape.desktop", None),
            ("invalid", "files.desktop", None),
            ("Terminal", "terminal.desktop", '"not-an-array"'),
            ("Terminal", "terminal.desktop", '[""]'),
            ("Terminal", "terminal.desktop", '["bad\\u0000command"]'),
        ]:
            try:
                apps.set_default(key, identifier, command)
            except (ValueError, OSError):
                pass
            else:
                raise AssertionError("Invalid selection accepted")
            assert before == ((config / "mimeapps.list").read_bytes(), shell.read_bytes())
        real_run = apps.run
        def fail_after_write(*args):
            result = real_run(*args)
            if args[:2] == ("xdg-mime", "default"):
                raise ValueError("Simulated failure after associations changed")
            return result
        with patch.object(apps, "run", fail_after_write):
            try:
                apps.set_default("File manager", "browser.desktop")
            except ValueError:
                pass
            else:
                raise AssertionError("Expected failure")
        assert before == ((config / "mimeapps.list").read_bytes(), shell.read_bytes()), "Rollback lost settings"
        # Editing copies system / Flatpak entries into the user override and opens the selected editor.
        exported = base / "flatpak/exports/share/applications"
        exported.mkdir(parents=True)
        source = exported / "sample-flatpak.desktop"
        source.write_text("[Desktop Entry]\nType=Application\nName=Sample Flatpak\nExec=/usr/bin/true\n")
        apps.set_default("Text files", "browser.desktop")
        with patch.dict(os.environ, {"XDG_DATA_DIRS": str(exported.parent)}), patch.object(apps.os, "execvp") as execute:
            apps.edit_entry("sample-flatpak.desktop")
            target = applications / "sample-flatpak.desktop"
            assert target.read_bytes() == source.read_bytes()
            assert execute.call_args.args == ("gtk-launch", ["gtk-launch", "--", "browser.desktop", str(target)])
        # Launch the real CLI with a harmless terminal executable, proving runtime resolution.
        apps.set_default("Terminal", "terminal.desktop", '["/usr/bin/printf", "selected-terminal"]')
        output = subprocess.check_output(["python3", str(Path(apps.__file__)), "launch", "Terminal"], env=env, text=True)
        assert output == "selected-terminal"
        # Malformed shell JSON must not change any MIME defaults.
        shell.write_text("{")
        mime_before = (config / "mimeapps.list").read_bytes()
        try:
            apps.set_default("File manager", "browser.desktop")
        except ValueError:
            pass
        else:
            raise AssertionError("Malformed configuration overwritten")
        assert shell.read_text() == "{" and (config / "mimeapps.list").read_bytes() == mime_before
print("PASS: XDG + shell defaults, MIME families, compatible apps, runtime launch, terminal flags, validation, rollback")
