"""Rename photos and videos to YYYY-MM-DD_description.ext, described by a vision model on llama-server."""

import argparse
import base64
import datetime
import json
import os
import re
import subprocess
import sys
import tempfile
import urllib.request
from pathlib import Path

IMAGE_EXTS = {".jpg", ".jpeg", ".png", ".heic", ".heif", ".webp", ".gif"}
VIDEO_EXTS = {".mov", ".mp4", ".m4v"}
GENERATED = re.compile(
    r"^(?:"
    r"[A-Za-z0-9]{1,5}_?[A-Z]?\d{3,}"  # IMG_1234, IMG_E0296, GOPR5869, P7200256, 362A2116
    r"|(?:IMG|VID|PXL|MVIMG)_\d[\w]*"  # IMG_20240626_153725478_HDR_Original
    r"|[0-9A-Fa-f]{8}(?:-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}"  # UUID
    r"|(?:joined_video_)?[0-9a-f]{16,}"  # content hash
    r"|AF1Qip[\w=-]+"  # Google Photos
    r"|[\d_ .-]+"  # 20190518_155059, 2026-02-03_21-25-27, 2026-12-28 16.48.59
    r"|\d{8}[A-Z][A-Z0-9]+"  # 20250811DEAA0001D005, scanned film
    r"|Screenshot.*"
    r"|slideshow(?:_\d+)?"
    r"|image"
    r")(?: ?\(\d+\)| \d+|_\d)*$"  # copy suffixes: " (2)", " 2", "_1"
)
NAME_DATE = re.compile(r"(?<!\d)(\d{4})-?(\d{2})-?(\d{2})(?!\d)")
FOLDER_MONTH = re.compile(r"^(\d{4})-(\d{2})$")
EXIF_DATE = re.compile(r"^(\d{4})[:-](\d{2})[:-](\d{2})")
DATE_TAGS = ["-DateTimeOriginal", "-CreateDate", "-DateCreated", "-MediaCreateDate", "-CreationDate"]
MAX_SLUG_CHARS = 60
PREVIEW_PIXELS = 1024
# Groups between model unloads, which bound the server memory that cached image prompts hold.
UNLOAD_EVERY = 100
PROMPT = (
    "Name this photo for a file name. Reply with 2 to 6 lowercase words that say what it shows, "
    "most specific first: name readable part numbers, boards, tools or places. "
    "No dates, no filler like 'photo of'."
)


def media_kind(path):
    """Return "image", "video", or None for a path, by extension."""
    ext = path.suffix.lower()
    if ext in IMAGE_EXTS:
        return "image"
    if ext in VIDEO_EXTS:
        return "video"
    return None


def is_generated(path):
    """Return whether a file's stem is one a camera, phone or app made, not a person."""
    return bool(GENERATED.match(path.stem))


def name_date(stem):
    """Return the first valid YYYY-MM-DD date written in a file stem, or None."""
    for match in NAME_DATE.finditer(stem):
        try:
            day = datetime.date(*map(int, match.groups()))
        except ValueError:
            continue
        if 1990 <= day.year <= 2100:
            return day.isoformat()
    return None


def folder_date(path):
    """Return the first day of the month that a YYYY-MM parent directory names, or None."""
    for parent in path.parents:
        match = FOLDER_MONTH.match(parent.name)
        if match:
            try:
                return datetime.date(*map(int, match.groups()), 1).isoformat()
            except ValueError:
                continue
    return None


def slug(description):
    """Return a description as a lowercase, underscore-separated file name part, or "" if none is left."""
    text = re.sub(r"[^a-z0-9]+", "_", description.lower()).strip("_")
    return text[:MAX_SLUG_CHARS].rstrip("_")


def exif_date(values):
    """Return the first valid YYYY-MM-DD among exiftool date values, or None."""
    for value in values:
        match = EXIF_DATE.match(value.strip())
        if not match:
            continue
        try:
            return datetime.date(*map(int, match.groups())).isoformat()
        except ValueError:
            continue
    return None


def free_stem(directory, base, exts):
    """Return the first stem among base, base_2, base_3, ... that is free in a directory for every extension."""
    stem, n = base, 2
    while any((directory / f"{stem}{ext}").exists() for ext in exts):
        stem, n = f"{base}_{n}", n + 1
    return stem


def plan_moves(files, directory, date, name):
    """Return (old, new) paths that give a group of files one free DATE_NAME stem in a directory.

    With no name, each file keeps its own stem, made free the same way.
    """
    if name is None:
        return [(path, directory / f"{free_stem(directory, path.stem, [path.suffix])}{path.suffix}")
                for path in files]
    exts = [path.suffix.lower() for path in files]
    stem = free_stem(directory, f"{date}_{name}", exts)
    return [(path, directory / f"{stem}{ext}") for path, ext in zip(files, exts)]


def groups(paths):
    """Return media files with generated names, grouped so a Live Photo's image and video share one name.

    Each group is a list with its image (if any) first; files are grouped by
    directory and stem.
    """
    by_stem = {}
    for path in paths:
        if media_kind(path) and is_generated(path):
            by_stem.setdefault((path.parent, path.stem), []).append(path)
    return [
        sorted(files, key=lambda p: (media_kind(p) != "image", p.name))
        for _, files in sorted(by_stem.items(), key=lambda item: (str(item[0][0]), item[0][1]))
    ]


def media_files(roots):
    """Return every file under the given files and directories, sorted, skipping hidden ones."""
    found = []
    for root in map(Path, roots):
        if root.is_dir():
            for dirpath, dirnames, filenames in os.walk(root):
                dirnames[:] = sorted(d for d in dirnames if not d.startswith("."))
                found += [Path(dirpath) / f for f in filenames if not f.startswith(".")]
        elif root.is_file():
            found.append(root)
    return sorted(found)


def taken_date(path):
    """Return the date a file was taken: from its metadata, its name, a YYYY-MM folder, or its modification time."""
    result = subprocess.run(
        ["exiftool", "-api", "QuickTimeUTC", "-s3", *DATE_TAGS, str(path)],
        capture_output=True,
        text=True,
        check=False,
    )
    date = exif_date(result.stdout.splitlines()) or name_date(path.stem) or folder_date(path.absolute())
    if date:
        return date
    return datetime.date.fromtimestamp(path.stat().st_mtime).isoformat()


def preview_jpeg(path, out):
    """Write a small JPEG of an image, or of a video's first second, to a path."""
    size = f"{PREVIEW_PIXELS}x{PREVIEW_PIXELS}>"
    if media_kind(path) == "video":
        command = [
            "ffmpeg", "-loglevel", "error", "-y", "-ss", "1", "-i", str(path), "-frames:v", "1",
            "-vf", f"scale='min({PREVIEW_PIXELS},iw)':-2", str(out),
        ]
        if subprocess.run(command, check=False).returncode == 0 and out.exists():
            return
        command[4:6] = []
        subprocess.run(command, check=True)
    else:
        subprocess.run(
            ["magick", f"{path}[0]", "-auto-orient", "-resize", size, "-quality", "85", str(out)],
            check=True,
        )


def describe(jpeg, host, model):
    """Return the model's short description of a JPEG."""
    image = "data:image/jpeg;base64," + base64.b64encode(jpeg.read_bytes()).decode()
    body = {
        "model": model,
        "messages": [
            {
                "role": "user",
                "content": [
                    {"type": "text", "text": PROMPT},
                    {"type": "image_url", "image_url": {"url": image}},
                ],
            }
        ],
        "chat_template_kwargs": {"enable_thinking": False},
        "max_tokens": 64,
        "response_format": {
            "type": "json_schema",
            "json_schema": {
                "name": "photo_name",
                "schema": {
                    "type": "object",
                    "properties": {"description": {"type": "string"}},
                    "required": ["description"],
                },
            },
        },
        "temperature": 0,
    }
    request = urllib.request.Request(
        f"{host}/v1/chat/completions", json.dumps(body).encode(), {"Content-Type": "application/json"}
    )
    with urllib.request.urlopen(request, timeout=600) as response:
        content = json.load(response)["choices"][0]["message"]["content"]
    return json.loads(content)["description"]


def unload(host, model):
    """Ask the llama-server router to unload a model now."""
    body = json.dumps({"model": model}).encode()
    request = urllib.request.Request(f"{host}/models/unload", body, {"Content-Type": "application/json"})
    with urllib.request.urlopen(request, timeout=60):
        pass


def try_unload(host, model):
    """Unload a model, reporting a failure without raising it."""
    try:
        unload(host, model)
    except OSError as err:
        print(f"photo-name: unload {model}: {err}", file=sys.stderr)


def name_group(files, into, host, model, dry_run):
    """Rename one group of files to a shared dated description; return the (old, new) pairs.

    With ``into``, files move to that directory, under their own names if the
    description fails.

    Raises:
        Exception: if the description fails and there is no ``into``.
    """
    lead = files[0]
    directory = Path(into) if into else lead.parent
    name, date = None, None
    try:
        with tempfile.TemporaryDirectory() as tmp:
            jpeg = Path(tmp) / "preview.jpeg"
            preview_jpeg(lead, jpeg)
            name = slug(describe(jpeg, host, model))
        if not name:
            raise ValueError("empty description")
        if not re.search("[a-z]", name):
            name = media_kind(lead)
        date = taken_date(lead)
    except Exception as err:  # noqa: BLE001
        print(f"photo-name: {lead}: {err}", file=sys.stderr)
        if not into:
            raise
        name, date = None, None
    moves = plan_moves(files, directory, date, name)
    if not dry_run:
        for old, new in moves:
            os.replace(old, new)
    return moves


def main(argv):
    """Rename the media with generated names under the given paths; return the exit status."""
    parser = argparse.ArgumentParser(prog="photo-name", description=__doc__)
    parser.add_argument("paths", nargs="+", help="files or directories to name")
    parser.add_argument("--into", help="move named files to this directory")
    parser.add_argument("--dry-run", action="store_true", help="print the new names only")
    args = parser.parse_args(argv)
    host = os.environ.get("PHOTO_NAME_HOST", "http://127.0.0.1:8080")
    if "://" not in host:
        host = f"http://{host}"
    model = os.environ.get("PHOTO_NAME_MODEL", "gemma-4-26b-a4b-qat")
    failed = 0
    count = 0
    for count, files in enumerate(groups(media_files(args.paths)), 1):
        if count % UNLOAD_EVERY == 0:
            try_unload(host, model)
        try:
            for old, new in name_group(files, args.into, host, model, args.dry_run):
                print(f"{old} -> {new}", flush=True)
        except Exception:  # noqa: BLE001
            failed += 1
    if count % UNLOAD_EVERY:
        try_unload(host, model)
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
