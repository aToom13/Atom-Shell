#!/usr/bin/env python3
import html
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path
from urllib.parse import urlsplit


YTDLP = ["yt-dlp", "--ignore-config", "--no-playlist", "--js-runtimes", "node", "--socket-timeout", "12"]
FORMAT_ID = r"[a-zA-Z0-9_-]+"
BEFORE_DOWNLOAD = "before_dl:BEGIN %(title)j\t%(requested_formats.:.{format_id,filesize,filesize_approx})j\t%(format_id)j\t%(filesize)j\t%(filesize_approx)j"
DOWNLOAD_PROGRESS = "download:PROGRESS %(progress.{status,downloaded_bytes,total_bytes,total_bytes_estimate,speed})j\t%(info.format_id)j"


def qualities(formats):
    video, audio = {}, {}
    for item in reversed(formats):
        selector = item.get("format_id", "")
        if item.get("has_drm") or not re.fullmatch(FORMAT_ID, selector):
            continue
        ext = (item.get("ext") or "").upper()
        has_video = item.get("vcodec") not in (None, "none")
        has_audio = item.get("acodec") not in (None, "none")
        height = item.get("height")
        width = item.get("width")
        if has_video and height:
            resolution = min(height, width or height)
            fps = round(item.get("fps") or 0)
            quality = f"{resolution}p" + (f" / {fps} fps" if fps else "")
            video.setdefault((resolution, fps), {
                "name": quality,
                "detail": ext if has_audio else "",
                "selector": selector if has_audio else f"{selector}+bestaudio",
            })
        elif has_audio and not has_video:
            bitrate = round(item.get("abr") or item.get("tbr") or 0)
            codec = item["acodec"].split(".")[0]
            detail = ext if codec != "opus" else f"Opus / {ext}"
            quality = f"{bitrate} kbps" if bitrate else detail
            audio.setdefault((bitrate, codec, ext), {
                "name": quality,
                "detail": detail if bitrate else "",
                "selector": selector,
            })
    return {
        "video": [video[key] for key in sorted(video, reverse=True)],
        "audio": [audio[key] for key in sorted(audio, reverse=True)],
    }


def notify(title, body, *, notification_id="", percent=None, action=None):
    args = ["notify-send", "--app-name=Caelestia", "--icon=folder-download"]
    if notification_id.isdecimal():
        args += ["--replace-id", notification_id]
    if percent is not None:
        args += ["--print-id", "--expire-time=0", f"--hint=int:value:{percent}"]
    if action:
        args += ["--action", f"open={action}"]
    try:
        result = subprocess.run([*args, "--", title, html.escape(body)], text=True, capture_output=True,
                                timeout=None if action else 3)
        return result.stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        return ""


def download(url, kind, selector, success_title, failure_title, open_label, running_title, preparing_label):
    notification_id = notify(running_title, preparing_label, percent=0)
    saved = ""
    title = ""
    sizes, transferred = {}, {}
    try:
        directory = Path(subprocess.check_output(["xdg-user-dir", "VIDEOS" if kind == "video" else "MUSIC"], text=True).rstrip("\n"))
        if not directory.is_absolute():
            raise OSError("Invalid download directory")
        command = [
            *YTDLP, "--no-overwrites", "--progress", "--newline", "--progress-delta", "1",
            "--output-na-placeholder", "null", "--print", BEFORE_DOWNLOAD, "--progress-template", DOWNLOAD_PROGRESS,
            "--print", "after_move:SAVED %(filepath)j", "--no-simulate",
            "-P", str(directory), "-o", "%(title).150B [%(id)s - %(format_id)s].%(ext)s", "-f", selector, "--", url,
        ]
        with tempfile.TemporaryFile(mode="w+t", encoding="utf-8") as errors, subprocess.Popen(
            command, text=True, stdout=subprocess.PIPE, stderr=errors, errors="replace",
        ) as process:
            for line in process.stdout:
                event, _, payload = line.rstrip("\n").partition(" ")
                if event == "BEGIN":
                    title, streams, format_id, exact_size, estimated_size = map(json.loads, payload.split("\t"))
                    sizes = ({s["format_id"]: s.get("filesize") or s.get("filesize_approx") for s in streams}
                             if streams else {format_id: exact_size or estimated_size})
                elif event == "PROGRESS":
                    progress, format_id = map(json.loads, payload.split("\t"))
                    received = progress.get("downloaded_bytes") or 0
                    total = progress.get("total_bytes") or progress.get("total_bytes_estimate")
                    sizes[format_id] = total or sizes.get(format_id)
                    transferred[format_id] = received
                    if all(sizes.values()):
                        value = min(100, int(100 * sum(transferred.values()) / sum(sizes.values())))
                        percentage = f"{value}%"
                    elif total:
                        value = min(100, int(100 * received / total))
                        percentage = f"{list(sizes).index(format_id) + 1}/{len(sizes)}: {value}%"
                    else:
                        value, percentage = 0, "--%"
                    rate = progress.get("speed") or 0
                    speed = f"{rate / 1048576:.1f} MiB/s" if rate >= 1048576 else f"{rate / 1024:.0f} KiB/s"
                    if not rate or progress.get("status") != "downloading":
                        speed = "--"
                    body = f"{percentage} | {speed}" + (f"\n{title}" if title else "")
                    notification_id = notify(running_title, body, notification_id=notification_id, percent=value) or notification_id
                elif event == "SAVED":
                    saved = json.loads(payload)
            if code := process.wait():
                errors.seek(0)
                raise subprocess.CalledProcessError(code, command, stderr=errors.read())
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        reason = (getattr(error, "stderr", None) or "").strip() or str(error)
        notify(failure_title, reason.splitlines()[-1][:250], notification_id=notification_id)
        return

    if notify(success_title, Path(saved).name if saved else str(directory), notification_id=notification_id,
              action=open_label) == "open":
        subprocess.run(["gio", "open", "--", str(directory)])


def main(args):
    command, url, *options = args
    parsed = urlsplit(url)
    host = parsed.hostname or ""
    if parsed.scheme not in {"https", "http"} or parsed.username is not None or not (host in {"youtube.com", "youtu.be"} or host.endswith(".youtube.com")):
        raise SystemExit("Expected a YouTube link")
    if command == "formats" and not options:
        result = subprocess.run([*YTDLP, "--dump-single-json", "--skip-download", "--retries", "1", "--", url],
                                text=True, stdout=subprocess.PIPE, check=True, timeout=35)
        print(json.dumps(qualities(json.loads(result.stdout).get("formats", []))))
    elif command == "download" and len(options) == 7:
        kind, selector, *labels = options
        if kind not in {"video", "audio"} or not re.fullmatch(FORMAT_ID + (r"(?:\+bestaudio)?" if kind == "video" else ""), selector):
            raise SystemExit("Invalid download format")
        download(url, kind, selector, *labels)
    else:
        raise SystemExit("Invalid download request")


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except subprocess.TimeoutExpired:
        sys.exit("YouTube did not respond in time")
    except subprocess.CalledProcessError as error:
        sys.exit(error.returncode)
    except (OSError, ValueError) as error:
        sys.exit(str(error))
