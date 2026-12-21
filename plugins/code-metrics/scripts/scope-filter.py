#!/usr/bin/env python3
"""Normalize a scope listing to the regular text files it names.

    scope-filter.py --paths-from <file>

Reads one path per line and prints the paths that survive, one per line, in
first-seen order:

- a carriage return is stripped, a backslash becomes a forward slash, and a
  leading `./` is dropped, so the same file listed two ways is one entry;
- a repeated path is printed once;
- a path that is not a regular file (a directory, a dangling symlink, a path
  git listed that was deleted from the working tree) is dropped;
- a file whose first 8000 bytes hold a NUL byte is dropped as binary, the same
  sniff `grep -I` performs without depending on GNU grep.

Exit 0 when the list was filtered, 2 on a usage error.
"""

from __future__ import annotations

import os
import pathlib
import stat
import sys
from concurrent.futures import ThreadPoolExecutor

MIN_PYTHON = (3, 9)
SNIFF_BYTES = 8000
PARALLEL_THRESHOLD = 256
KNOWN_TEXT_EXTS = frozenset(
    {
        ".py",
        ".pyi",
        ".ts",
        ".tsx",
        ".mts",
        ".cts",
        ".js",
        ".jsx",
        ".mjs",
        ".cjs",
        ".sh",
        ".bash",
        ".go",
        ".cs",
        ".md",
        ".json",
        ".jsonl",
        ".yaml",
        ".yml",
        ".toml",
        ".txt",
        ".csv",
        ".tsv",
        ".html",
        ".css",
        ".xml",
        ".svg",
        ".ini",
        ".cfg",
        ".conf",
        ".sql",
        ".rb",
        ".rs",
        ".java",
        ".c",
        ".h",
        ".cpp",
        ".hpp",
        ".ps1",
        ".bat",
        ".cmd",
        ".gitignore",
        ".gitattributes",
        ".editorconfig",
        ".gitkeep",
    }
)


def _is_known_text_ext(path: str) -> bool:
    base = path.rsplit("/", 1)[-1]
    dot = base.rfind(".")
    if dot < 0:
        return False
    return base[dot:].lower() in KNOWN_TEXT_EXTS


def normalize(path: str) -> str:
    path = path.rstrip("\r").replace("\\", "/")
    while path.startswith("./"):
        path = path[2:]
    return path


def _check_text_file(path: str) -> tuple[bool, str | None]:
    try:
        st = pathlib.Path(path).stat()
    except OSError:
        return False, None
    if not stat.S_ISREG(st.st_mode):
        return False, None
    try:
        fd = os.open(path, os.O_RDONLY | getattr(os, "O_BINARY", 0))
    except OSError as exc:
        return False, f"scope-filter.py: dropped, cannot read: {path} ({exc.strerror})"
    try:
        chunk = os.read(fd, SNIFF_BYTES)
    except OSError as exc:
        return False, f"scope-filter.py: dropped, cannot read: {path} ({exc.strerror})"
    finally:
        os.close(fd)
    return b"\0" not in chunk, None


def is_text_file(path: str) -> bool:
    ok, err = _check_text_file(path)
    if err:
        print(err, file=sys.stderr)
    return ok


def _check_tracked_readable(path: str) -> tuple[bool, str | None]:
    if not pathlib.Path(path).is_file():
        return False, None
    if not os.access(path, os.R_OK):
        return (
            False,
            f"scope-filter.py: dropped, cannot read: {path} (Permission denied)",
        )
    return True, None


def filter_paths(lines: list[str], tracked: set[str] | None = None) -> list[str]:
    seen: set[str] = set()
    unique: list[str] = []
    for raw in lines:
        path = normalize(raw)
        if not path or path in seen:
            continue
        seen.add(path)
        unique.append(path)

    def _eval(path: str) -> tuple[bool, str | None]:
        if tracked and path in tracked and _is_known_text_ext(path):
            return _check_tracked_readable(path)
        return _check_text_file(path)

    if len(unique) < PARALLEL_THRESHOLD:
        kept: list[str] = []
        for path in unique:
            ok, err = _eval(path)
            if err:
                print(err, file=sys.stderr)
            elif ok:
                kept.append(path)
        return kept
    workers = min(8, max(2, os.cpu_count() or 4))
    kept = []
    with ThreadPoolExecutor(max_workers=workers) as pool:
        for path, (ok, err) in zip(unique, pool.map(_eval, unique)):  # noqa: B905  # Python 3.9 minimum (MIN_PYTHON)
            if err:
                print(err, file=sys.stderr)
            elif ok:
                kept.append(path)
    return kept


def main(argv: list[str]) -> int:
    paths_file: str | None = None
    tracked_file: str | None = None
    i = 0
    while i < len(argv):
        if argv[i] == "--paths-from" and i + 1 < len(argv):
            paths_file = argv[i + 1]
            i += 2
        elif argv[i] == "--git-tracked" and i + 1 < len(argv):
            tracked_file = argv[i + 1]
            i += 2
        else:
            print(
                "usage: scope-filter.py --paths-from <file> [--git-tracked <file>]",
                file=sys.stderr,
            )
            return 2
    if not paths_file:
        print(
            "usage: scope-filter.py --paths-from <file> [--git-tracked <file>]",
            file=sys.stderr,
        )
        return 2
    try:
        with pathlib.Path(paths_file).open(
            encoding="utf-8", errors="surrogateescape"
        ) as handle:
            lines = handle.read().split("\n")
    except OSError as exc:
        print(f"scope-filter.py: {exc}", file=sys.stderr)
        return 2
    tracked: set[str] | None = None
    if tracked_file:
        try:
            with pathlib.Path(tracked_file).open(
                encoding="utf-8", errors="surrogateescape"
            ) as handle:
                tracked = {
                    normalize(line) for line in handle.read().split("\n") if line
                }
        except OSError as exc:
            print(f"scope-filter.py: {exc}", file=sys.stderr)
            return 2
    out = sys.stdout
    for path in filter_paths(lines, tracked=tracked):
        out.write(path + "\n")
    return 0


if __name__ == "__main__":
    if sys.version_info < MIN_PYTHON:
        print(
            f"scope-filter.py needs Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]} or later",
            file=sys.stderr,
        )
        sys.exit(2)
    sys.exit(main(sys.argv[1:]))
