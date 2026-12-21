#!/usr/bin/env python3
"""Gitignore-style path matching at the Python 3.9 floor.

The consumer's `docs/conventions/ecosystems/<language>.yaml` files declare `globs` in the
gitignore dialect (`*.sh`, `src/**/*.ts`, `**/vendor/**`). `fnmatch` treats
`*` as crossing `/` and knows nothing of `**`, and `glob.translate` arrived in
3.13, so this module owns the translation.

Rules implemented (the subset the ecosystem-commands examples use):

- `*` matches within one path segment, never `/`.
- `?` matches one character other than `/`.
- `**` matches any number of segments, including none, when it stands alone
  between separators (`a/**/b`, `**/b`, `a/**`); elsewhere it behaves as `*`.
- `[...]` is a character class passed through to the regex.
- A pattern with no `/` (a trailing one aside) matches the basename at any
  depth, as gitignore does; a pattern with a `/` is anchored at the root of
  the path it is matched against.
- Paths are compared with forward slashes; a Windows path is normalized first.

Command line: `pathglob.py <pattern> <path>...` prints the matching paths one
per line and exits 0 (exit 2 on a usage error). `--any` exits 0 when at least
one path matches and 1 otherwise, printing nothing.
"""

from __future__ import annotations

import contextlib
import json
import os
import pathlib
import posixpath
import re
import sys

MIN_PYTHON = (3, 9)

_USAGE = (
    "usage: pathglob.py [--any] <pattern> [--paths-from <file>] <path>...\n"
    "       pathglob.py --exclude-from <patterns> --paths-from <scope-map> "
    "--kept-out <file> --counts-out <file>"
)


def _normalize(path: str) -> str:
    path = path.replace("\\", "/")
    trailing = path.endswith("/")
    if (
        "/./" in path
        or "/../" in path
        or "//" in path
        or path.startswith("../")
        or path.endswith(("/.", "/.."))
    ):
        path = posixpath.normpath(path)
        if trailing and not path.endswith("/"):
            path += "/"
    while path.startswith("./"):
        path = path[2:]
    return path


def _norm_abs_parts(path: pathlib.PurePath) -> tuple[str, list[str]]:
    abs_path: pathlib.PurePath = (
        path if path.is_absolute() else pathlib.Path.cwd() / path
    )
    parts: list[str] = []
    for part in abs_path.parts[1:]:
        if part in ("", "."):
            continue
        if part == "..":
            if parts:
                parts.pop()
        else:
            parts.append(part)
    return abs_path.anchor, parts


def _relpath(target: pathlib.PurePath, start: pathlib.PurePath) -> str:
    target_anchor, target_parts = _norm_abs_parts(target)
    start_anchor, start_parts = _norm_abs_parts(start)
    if target_anchor.lower() != start_anchor.lower():
        raise ValueError(
            f"path is on mount {target_anchor!r}, start on {start_anchor!r}"
        )
    fold = (
        os.name == "nt"
        or isinstance(target, pathlib.PureWindowsPath)
        or isinstance(start, pathlib.PureWindowsPath)
    )
    common = 0
    while (
        common < len(target_parts)
        and common < len(start_parts)
        and (
            target_parts[common].lower() == start_parts[common].lower()
            if fold
            else target_parts[common] == start_parts[common]
        )
    ):
        common += 1
    rel_parts = [".."] * (len(start_parts) - common) + target_parts[common:]
    return "/".join(rel_parts) if rel_parts else "."


def root_relative(path: str, root: str) -> str:
    """The path relative to `root` with forward slashes; unchanged without a root.

    A cwd-relative path is joined onto the working directory first, so a run
    from a subdirectory (where the dispatcher names files `../../lib/x.sh`) and
    a run from the root name a file the same way. Shared by the report
    summarizer, the registry filter, and the clone-class merge so the three
    never disagree on what "root-relative" means.
    """
    path = (path or "").replace("\\", "/")
    if root:
        absolute = (
            pathlib.Path(path)
            if pathlib.Path(path).is_absolute()
            else pathlib.Path.cwd() / path
        )
        with contextlib.suppress(ValueError):
            path = _relpath(absolute, pathlib.Path(root))
    return _normalize(path)


def translate(pattern: str) -> str:
    """Return an anchored regex for a gitignore-style glob."""
    pattern = _normalize(pattern)
    directory = pattern.endswith("/")
    pattern = pattern.rstrip("/")
    if directory and pattern:
        pattern += "/**"
    anchored = "/" in pattern
    if pattern.startswith("/"):
        pattern = pattern[1:]
    segments = pattern.split("/")
    parts: list[str] = []
    for index, segment in enumerate(segments):
        last = index == len(segments) - 1
        if segment == "**":
            parts.append(".*" if last else "(?:.*/)?")
            continue
        piece = ""
        i = 0
        while i < len(segment):
            ch = segment[i]
            if ch == "*":
                piece += "[^/]*"
            elif ch == "?":
                piece += "[^/]"
            elif ch == "[":
                close = segment.find("]", i + 1)
                if close == -1:
                    piece += re.escape(ch)
                else:
                    body = segment[i + 1 : close]
                    if body.startswith("!"):
                        body = "^" + body[1:]
                    piece += "[" + body.replace("\\", "\\\\") + "]"
                    i = close
            else:
                piece += re.escape(ch)
            i += 1
        parts.append(piece + ("" if last else "/"))
    body = "".join(parts)
    body = body.replace("(?:.*/)?/", "(?:.*/)?")
    prefix = "^" if anchored else "^(?:.*/)?"
    return prefix + body + "$"


def matches(pattern: str, path: str) -> bool:
    return re.match(translate(pattern), _normalize(path)) is not None


def _compile_pattern(pattern: str) -> re.Pattern[str] | None:
    try:
        return re.compile(translate(pattern))
    except re.error as exc:
        print(
            f"pathglob.py: {pattern!r} is not a usable glob: {exc}",
            file=sys.stderr,
        )
        return None


def _run_batch_exclude(
    patterns_file: str, paths_file: str, kept_out: str, counts_out: str
) -> int:
    try:
        with pathlib.Path(patterns_file).open(encoding="utf-8") as handle:
            patterns = [line.rstrip("\r\n") for line in handle if line.strip()]
    except OSError as exc:
        print(f"pathglob.py: {exc}", file=sys.stderr)
        return 2
    compiled: list[tuple[str, re.Pattern[str]]] = []
    for pattern in patterns:
        regex = _compile_pattern(pattern)
        if regex is None:
            return 2
        compiled.append((pattern, regex))
    try:
        with pathlib.Path(paths_file).open(
            encoding="utf-8", errors="surrogateescape"
        ) as handle:
            raw_lines = [line.rstrip("\r\n") for line in handle if line.strip()]
    except OSError as exc:
        print(f"pathglob.py: {exc}", file=sys.stderr)
        return 2
    counts = [0] * len(compiled)
    kept: list[str] = []
    excluded = 0
    for line in raw_lines:
        if "\t" in line:
            root_rel, cwd_rel = line.split("\t", 1)
        else:
            root_rel = cwd_rel = line
        norm = _normalize(root_rel)
        hit_any = False
        for idx, (_, regex) in enumerate(compiled):
            if regex.match(norm):
                counts[idx] += 1
                hit_any = True
        if hit_any:
            excluded += 1
        else:
            kept.append(cwd_rel)
    rows = [
        {"pattern": pattern, "files": count}
        for (pattern, _), count in zip(compiled, counts)  # noqa: B905  # Python 3.9 minimum (MIN_PYTHON)
        if count > 0
    ]
    try:
        with pathlib.Path(kept_out).open(
            "w", encoding="utf-8", errors="surrogateescape"
        ) as handle:
            if kept:
                handle.write("\n".join(kept) + "\n")
        with pathlib.Path(counts_out).open("w", encoding="utf-8") as handle:
            json.dump({"excluded": excluded, "rows": rows}, handle)
    except OSError as exc:
        print(f"pathglob.py: {exc}", file=sys.stderr)
        return 2
    return 0


def main(argv: list[str]) -> int:
    args = list(argv)
    if args and args[0] == "--exclude-from":
        if (
            len(args) != 8
            or args[2] != "--paths-from"
            or args[4] != "--kept-out"
            or args[6] != "--counts-out"
        ):
            print(_USAGE, file=sys.stderr)
            return 2
        return _run_batch_exclude(args[1], args[3], args[5], args[7])
    any_mode = False
    listed: list[str] = []
    if args and args[0] == "--any":
        any_mode = True
        args = args[1:]
    if len(args) >= 3 and args[1] == "--paths-from":
        try:
            with pathlib.Path(args[2]).open(encoding="utf-8") as handle:
                listed = [line.rstrip("\n") for line in handle if line.strip()]
        except OSError as exc:
            print(f"pathglob.py: {exc}", file=sys.stderr)
            return 2
        args = [args[0], *args[3:]]
    if not args or (len(args) < 2 and not listed):
        print(_USAGE, file=sys.stderr)
        return 2
    pattern, paths = args[0], listed + args[1:]
    try:
        regex = re.compile(translate(pattern))
    except re.error as exc:
        print(f"pathglob.py: {pattern!r} is not a usable glob: {exc}", file=sys.stderr)
        return 2
    hits = [p for p in paths if regex.match(_normalize(p))]
    if any_mode:
        return 0 if hits else 1
    for hit in hits:
        print(hit)
    return 0


if __name__ == "__main__":
    if sys.version_info < MIN_PYTHON:
        print(
            f"pathglob.py needs Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]} or later",
            file=sys.stderr,
        )
        sys.exit(2)
    sys.exit(main(sys.argv[1:]))
