#!/usr/bin/env python3
"""Shared XDG associations, shell defaults and application launchers."""
import configparser
import fcntl
import json
import os
from pathlib import Path
import re
import shlex
import shutil
import subprocess
import sys
import tempfile
from autostart import installed_app, installed_app_path, read, run

GROUPS = {
    "Terminal": [],
    "Audio settings": [],
    "Media playback": ["video/mp4", "audio/mpeg"],
    "Web browser": ["x-scheme-handler/http", "x-scheme-handler/https", "text/html", "application/xhtml+xml"],
    "Email": ["x-scheme-handler/mailto"],
    "File manager": ["inode/directory", "application/x-directory"],
    "PDF documents": ["application/pdf"],
    "Text files": ["text/plain"],
    "Images": ["image/png", "image/jpeg", "image/webp", "image/gif"],
    "Videos": ["video/mp4", "video/webm", "video/x-matroska"],
    "Audio": ["audio/mpeg", "audio/ogg", "audio/flac"],
}
SHELL_ROLES = {"Terminal": "terminal", "Audio settings": "audio", "Media playback": "playback", "Videos": "playback", "File manager": "explorer"}
FALLBACKS = {"terminal": ["foot"], "audio": ["pavucontrol"], "playback": ["mpv"], "explorer": ["thunar"]}
MIME_PATTERN = r"[a-zA-Z0-9!#$&^_.+-]+/[a-zA-Z0-9!#$&^_.+-]+"


def config_dir():
    return Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))


def shell_config():
    path = config_dir() / "caelestia/shell.json"
    data = json.loads(path.read_text()) if path.exists() else {}
    if not isinstance(data, dict) or not isinstance(data.get("general", {}), dict) or not isinstance(data.get("general", {}).get("apps", {}), dict):
        raise ValueError("Invalid shell application configuration")
    return data


def command_for(key):
    role = SHELL_ROLES[key]
    command = shell_config().get("general", {}).get("apps", {}).get(role, FALLBACKS[role])
    if not isinstance(command, list) or not command or any(not isinstance(arg, str) or "\x00" in arg for arg in command) or not command[0]:
        raise ValueError("Invalid application command")
    return command


def mime_types(key):
    if key in GROUPS:
        return GROUPS[key].copy()
    if not re.fullmatch(MIME_PATTERN, key):
        raise ValueError("Enter a valid file type, such as application/pdf")
    return [key]


def supported_types(section):
    return [mime for mime in section.get("MimeType", "").split(";") if re.fullmatch(MIME_PATTERN, mime)]


def types_for(key, section):
    types = mime_types(key)
    prefixes = {"Images": ("image/",), "Videos": ("video/",), "Audio": ("audio/",), "Media playback": ("audio/", "video/")}.get(key, ())
    types += [mime for mime in supported_types(section) if prefixes and mime.startswith(prefixes)]
    if key == "Media playback":
        types += [mime for mime in supported_types(section) if mime in {
            "application/ogg", "application/x-ogg", "application/x-flac", "application/xspf+xml",
            "application/vnd.apple.mpegurl", "application/vnd.ms-wpl", "x-scheme-handler/rtsp",
            "x-scheme-handler/rtmp", "x-scheme-handler/mms", "x-scheme-handler/mmsh"}]
    return list(dict.fromkeys(types))


def query(key):
    types = mime_types(key)
    current = [run("xdg-mime", "query", "default", mime).strip() for mime in types]
    result = dict(key=key, current=current[0] if current else "", mixed=len(set(current)) > 1)
    if key in SHELL_ROLES:
        result["command"] = command_for(key)
    return result


def desktop_command(identifier, section):
    command = []
    for arg in shlex.split(section["Exec"]):
        if arg in ("%f", "%F", "%u", "%U", "%d", "%D", "%n", "%N", "%v", "%m"):
            continue
        if arg == "%i":
            if section.get("Icon"):
                command += ["--icon", section["Icon"]]
            continue
        arg = arg.replace("%c", section.get("Name", identifier)).replace("%k", str(installed_app_path(identifier)))
        if re.search(r"%(?!%)", arg.replace("%%", "")):
            raise ValueError("Unsupported desktop entry field code")
        command.append(arg.replace("%%", "%"))
    if not command:
        raise ValueError("This application has no startup command")
    return command


def atomic_write(path, content):
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = None
    try:
        with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as stream:
            temporary = Path(stream.name)
            stream.write(content)
            stream.flush()
            os.fsync(stream.fileno())
        if path.exists():
            temporary.chmod(path.stat().st_mode & 0o777)
        temporary.replace(path)
    finally:
        if temporary is not None:
            temporary.unlink(missing_ok=True)


def set_default(key, identifier, command_json=None):
    # Validate everything before changing any association.
    key = {"inode/directory": "File manager", "application/x-directory": "File manager"}.get(key, key)
    section = installed_app(identifier)["Desktop Entry"]
    types = types_for(key, section)
    role = SHELL_ROLES.get(key)
    command = json.loads(command_json) if command_json is not None else desktop_command(identifier, section)
    if not isinstance(command, list) or not command or any(not isinstance(arg, str) or "\x00" in arg for arg in command) or not command[0]:
        raise ValueError("Invalid application command")
    if key == "Terminal" and section.get("Terminal", "false").lower() == "true":
        raise ValueError("Choose a terminal emulator, not an application requiring a terminal")
    directory = config_dir()
    (directory / "caelestia").mkdir(parents=True, exist_ok=True)
    with (directory / "caelestia/default-apps.lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if role:
            shell_config()  # Refuse malformed configuration before touching MIME defaults.
        # xdg-mime may choose a desktop-specific file; keep every affected file for rollback.
        desktops = os.environ.get("XDG_CURRENT_DESKTOP", "").lower().split(":")
        paths = [directory / "mimeapps.list"]
        paths += [directory / f"{name}-mimeapps.list" for name in desktops if re.fullmatch(r"[a-z0-9_-]+", name)]
        data = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share")) / "applications"
        paths += [data / "mimeapps.list", data / "defaults.list"]
        original = {path: path.read_bytes() if path.exists() else None for path in paths}
        try:
            if types:
                run("xdg-mime", "default", identifier, *types)
                if any(run("xdg-mime", "query", "default", mime).strip() != identifier for mime in types):
                    raise ValueError("The system did not accept the new default application")
            if role:
                state = shell_config()  # Preserve unrelated settings changed during xdg-mime.
                state.setdefault("general", {}).setdefault("apps", {})[role] = command
                shell_path = directory / "caelestia/shell.json"
                original[shell_path] = shell_path.read_bytes() if shell_path.exists() else None
                atomic_write(shell_path, (json.dumps(state, ensure_ascii=False, indent=4) + "\n").encode())
        except Exception:
            # Only restore files changed by this operation.
            for path, content in original.items():
                if path.exists() and path.read_bytes() == content:
                    continue
                if content is None:
                    path.unlink(missing_ok=True)
                else:
                    atomic_write(path, content)
            raise


def candidates(key):
    types = mime_types(key)
    directories = [Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share"))]
    directories += [Path(path) for path in os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":") if path]
    seen, matches = set(), []
    for directory in directories:
        applications = directory / "applications"
        for path in applications.rglob("*.desktop"):
            identifier = str(path.relative_to(applications)).replace("/", "-")
            if identifier in seen:
                continue
            seen.add(identifier)
            try:
                section = read(path)["Desktop Entry"]
                if section.get("Type") != "Application" or not section.get("Exec") or section.get("Hidden", "false").lower() == "true":
                    continue
                categories = section.get("Categories", "").split(";")
                supported = supported_types(section)
                match = bool(set(types) & set(supported))
                if key == "Terminal":
                    match = "TerminalEmulator" in categories and section.get("Terminal", "false").lower() != "true"
                elif key == "File manager":
                    match = "FileManager" in categories or (not any(categories) and "inode/directory" in supported)
                elif key == "Web browser":
                    match = "WebBrowser" in categories or (not any(categories) and "x-scheme-handler/http" in supported)
                elif key == "Audio settings":
                    match = "Mixer" in categories
                elif key == "Media playback":
                    match = any(mime.startswith(("audio/", "video/")) for mime in supported)
                if match:
                    matches.append(identifier)
            except (OSError, ValueError, configparser.Error):
                continue
    return matches


def terminal_command(arguments):
    command = command_for("Terminal").copy()
    if not arguments:
        return command
    # ponytail: common terminal CLIs; add an explicit adapter for other flag conventions.
    name = Path(command[0]).name
    if command[-1] not in ("-e", "-x", "--"):
        if name == "wezterm":
            if "start" not in command:
                command.append("start")
            command.append("--")
        else:
            command.append({"gnome-terminal": "--", "kgx": "--", "tilix": "--", "xfce4-terminal": "-x", "mate-terminal": "-x", "terminator": "-x"}.get(name, "-e"))
    return command + arguments


def launch_command(key, arguments):
    if key == "Terminal":
        return terminal_command(arguments)
    if key in ("Audio settings",):
        return command_for(key) + arguments
    current = query(key)["current"]
    if not current:
        if key in SHELL_ROLES:
            return command_for(key) + arguments
        raise ValueError("No default application is configured")
    section = installed_app(current)["Desktop Entry"]
    if section.get("Terminal", "false").lower() == "true":
        return terminal_command(desktop_command(current, section) + arguments)
    return ["gtk-launch", "--", current, *arguments]


def edit_entry(identifier):
    source = installed_app_path(identifier)
    target = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share")) / "applications" / identifier
    if source != target:
        target.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(source, target)
    command = launch_command("Text files", [str(target)])
    os.execvp(command[0], command)


def main(args):
    action, *values = args
    if action == "list" and not values:
        print(json.dumps([query(key) for key in GROUPS]))
    elif action == "query" and len(values) == 1:
        print(json.dumps(query(values[0])))
    elif action == "candidates" and len(values) == 1:
        print(json.dumps(candidates(values[0])))
    elif action == "set" and len(values) in (2, 3):
        set_default(*values)
    elif action == "launch" and values:
        key, *arguments = values
        if arguments[:1] == ["--"]:
            arguments = arguments[1:]
        command = launch_command(key, arguments)
        os.execvp(command[0], command)
    elif action == "edit" and len(values) == 1:
        edit_entry(values[0])
    else:
        raise ValueError("Unknown default application action")


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except (OSError, ValueError, IndexError, configparser.Error, subprocess.SubprocessError) as error:
        print(getattr(error, "stderr", None) or str(error), file=sys.stderr)
        sys.exit(1)
