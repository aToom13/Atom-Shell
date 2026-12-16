#!/usr/bin/env python3
import os
import subprocess
import sys
import tempfile
from pathlib import Path


IMAGE_TYPES = {
    "image/png": ".png",
    "image/jpeg": ".jpg",
    "image/webp": ".webp",
    "image/gif": ".gif",
    "image/avif": ".avif",
    "image/bmp": ".bmp",
    "image/tiff": ".tiff",
}


def main():
    path = None
    try:
        types = subprocess.run(["wl-paste", "--list-types"], capture_output=True, text=True, timeout=3)
        mime = next((kind for kind in IMAGE_TYPES if kind in types.stdout.splitlines()), None)
        if not mime:
            return 2
        with tempfile.NamedTemporaryFile(dir=os.environ.get("XDG_RUNTIME_DIR"), prefix="caelestia-clipboard-",
                                         suffix=IMAGE_TYPES[mime], delete=False) as image:
            path = Path(image.name)
            subprocess.run(["wl-paste", "--no-newline", "--type", mime], stdout=image, check=True, timeout=10)
        if path.stat().st_size:
            subprocess.run(["gio", "open", "--", str(path)], check=True)
            return 0
    except (OSError, subprocess.SubprocessError) as error:
        print(error, file=sys.stderr)
    if path:
        path.unlink(missing_ok=True)
    return 4


if __name__ == "__main__":
    sys.exit(main())
