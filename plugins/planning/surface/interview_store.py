"""Page files of an interview: their JSON storage, limits, and the visual files beside them."""

from __future__ import annotations

import json
import os
import time
from pathlib import Path, PureWindowsPath
from typing import Any, cast

from file_replace import replace_file

SCHEMA_VERSION = "1.0"
EMPTY_RESPONSES: dict[str, Any] = {
    "schemaVersion": SCHEMA_VERSION,
    "seq": 0,
    "responses": {},
    "history": {},
    "events": [],
}
LINE_CAP = 500
MAX_VISUAL_FILE = 4 * 1024 * 1024
IMAGE_TYPES = {
    ".png": "png",
    ".jpg": "jpeg",
    ".jpeg": "jpeg",
    ".gif": "gif",
    ".webp": "webp",
    ".svg": "svg+xml",
}
RUNTIME_SUFFIXES = (".lock", ".tmp")


def runtime_path(rel: Path) -> bool:
    return any(
        p.startswith(".") or p.lower().endswith(RUNTIME_SUFFIXES) for p in rel.parts
    )


def _read_json_once(path: str | Path, default: Any) -> tuple[bool, Any]:
    try:
        with Path(path).open("r", encoding="utf-8") as f:
            return True, json.loads(f.read())
    except FileNotFoundError:
        return True, json.loads(json.dumps(default))
    except (json.JSONDecodeError, PermissionError):
        return False, None


def load_json(path: str | Path, default: Any) -> Any:
    """Read a JSON file; retry briefly when a writer is mid-replace. Missing file gives default."""
    for _ in range(10):
        ok, data = _read_json_once(path, default)
        if ok:
            return data
        time.sleep(0.05)
    raise RuntimeError(f"could not read {path}")


def save_json(path: str | Path, data: Any) -> None:
    text = json.dumps(data, indent=2, ensure_ascii=False) + "\n"
    replace_file(Path(path), text, 0o600)


def objects(items: list[Any] | None) -> list[dict[str, Any]]:
    """The JSON objects in a list read from a page file; a missing list has none."""
    found: list[Any] = [x for x in items or [] if isinstance(x, dict)]
    return cast(list[dict[str, Any]], found)


def read_visual_file(data_dir: str | Path, file: object) -> bytes | None:
    """Bytes of the regular file `file` names inside data_dir (at most MAX_VISUAL_FILE + 1 of them).

    None when file is not a string, or resolves outside data_dir (absolute, `..`, a symlink out),
    or is missing, not a regular file, a runtime path (see runtime_path), or has more than one
    hard link: a link's name says nothing about the file it shares, which can be a session file.
    A drive, anchor, UNC prefix, colon (an NTFS stream) or `..` part is refused before any
    filesystem call.
    """
    if (
        not isinstance(file, str)
        or not file
        or ":" in file
        or PureWindowsPath(file).anchor
        or ".." in file.replace("\\", "/").split("/")
    ):
        return None
    root = Path(data_dir).resolve()
    try:
        path = (root / file).resolve()
        if not path.is_file() or runtime_path(path.relative_to(root)):
            return None
        with Path(path).open("rb") as f:
            if os.fstat(f.fileno()).st_nlink > 1:
                return None
            return f.read(MAX_VISUAL_FILE + 1)
    except (OSError, ValueError, RuntimeError):
        return None
