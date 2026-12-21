"""The pieces every collector adapter shares: verb dispatch, paths, versions.

Each adapter under this directory implements the same contract
(design/contracts.md section 3) and differs only in the tool it drives, so the
file-list transport, the two path normalizers, the version scrape and the verb
ladder live here once and the per-adapter wording stays in the adapter.

The file-list transport is

    collect <language> <measure> [--paths-from <file>] [<file>...]

A whole repository's scope is thousands of paths, which does not fit in one
argument vector on every platform this plugin runs on (Git Bash under Windows
caps a native process's command line far below Linux). The dispatcher writes
the language's file list to a file and passes `--paths-from`; positional paths
still work, for a hand invocation or a test, and the two combine in order.

The listing is read with `surrogateescape`, as the dispatcher's scope filter
reads it, so a filename with bytes outside UTF-8 reaches the adapter intact.

Two path normalizers are kept, because the adapters need both and they are not
the same function: `relative_to_cwd` turns an absolute path a tool printed back
into a working-directory-relative one, and `normalize` collapses a path
lexically without touching whether it is absolute.
"""

from __future__ import annotations

import re
import shutil
import subprocess
import sys
from collections.abc import Callable
from pathlib import Path
from typing import NamedTuple

MIN_PYTHON = (3, 9)
PATHS_FROM = "--paths-from"
UNKNOWN_VERSION = "unknown-version"
VERSION = re.compile(r"(\d+\.\d+(?:\.\d+)?)")


def require_python(script: str) -> None:
    """Exit 2 when the interpreter is below the adapter set's floor."""
    if sys.version_info < MIN_PYTHON:
        print(
            f"{script} needs Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]} or later",
            file=sys.stderr,
        )
        sys.exit(2)


def files_from(args: list[str]) -> list[str]:
    """Expand `--paths-from <file>` within `args` into the paths it lists.

    Exits 2 with a message when the option has no value or the file cannot be
    read: an adapter that measured nothing because its list was missing must
    not report an empty language as measured.
    """
    files: list[str] = []
    remaining = iter(args)
    for arg in remaining:
        if arg != PATHS_FROM:
            files.append(arg)
            continue
        listing = next(remaining, None)
        if listing is None:
            print(f"{PATHS_FROM} needs a file", file=sys.stderr)
            raise SystemExit(2)
        try:
            with Path(listing).open(
                encoding="utf-8", errors="surrogateescape"
            ) as handle:
                files.extend(line.rstrip("\n") for line in handle if line.strip())
        except OSError as exc:
            print(f"{PATHS_FROM}: {exc}", file=sys.stderr)
            raise SystemExit(2) from exc
    return files


def _norm_segments(path: str) -> str:
    is_abs = path.startswith("/")
    parts: list[str] = []
    for seg in path.split("/"):
        if not seg or seg == ".":
            continue
        if seg == ".." and parts and parts[-1] != "..":
            parts.pop()
        elif seg != ".." or not is_abs:
            parts.append(seg)
    prefix = "/" if is_abs else ""
    return prefix + "/".join(parts) if parts else (prefix or ".")


def _relpath(target: Path, start: Path) -> str:
    t_parts = target.absolute().parts
    s_parts = start.absolute().parts
    if t_parts[:1] != s_parts[:1]:
        raise ValueError("paths are on different drives")
    common = 0
    while (
        common < len(t_parts)
        and common < len(s_parts)
        and t_parts[common] == s_parts[common]
    ):
        common += 1
    rel = ("..",) * (len(s_parts) - common) + t_parts[common:]
    return "/".join(rel) if rel else "."


def relative_to_cwd(path: str) -> str:
    """Forward slashes, and an absolute path made relative to the cwd.

    A path on another Windows drive has no relative form, so it is returned as
    the tool spelled it rather than raising.
    """
    path = path.replace("\\", "/")
    p = Path(path)
    if p.is_absolute():
        try:
            path = _relpath(p, Path.cwd())
        except ValueError:
            return path
    while path.startswith("./"):
        path = path[2:]
    return path.replace("\\", "/")


def normalize(path: str) -> str:
    """Forward slashes, no leading `./`, and collapsed path segments."""
    path = path.replace("\\", "/")
    while path.startswith("./"):
        path = path[2:]
    return _norm_segments(path)


def match_path(location: str, wanted_norm: dict[str, str]) -> str | None:
    """Map a path a tool printed back to the path the dispatcher passed.

    Tools that name files by absolute path are matched by exact normalized
    path first and then by path-segment suffix.
    """
    norm = normalize(location)
    if norm in wanted_norm:
        return wanted_norm[norm]
    for key, original in wanted_norm.items():
        if norm.endswith("/" + key):
            return original
    return None


def int_or_none(value: str | None) -> int | None:
    """The integer `value` spells, or None when it is absent or not one."""
    try:
        return int(value) if value is not None else None
    except ValueError:
        return None


def version_in(text: str) -> str | None:
    """The first dotted version number in `text`, or None."""
    match = VERSION.search(text)
    return match.group(1) if match else None


def version_or_unknown(text: str) -> str:
    """The first dotted version number in `text`, or `unknown-version`."""
    return version_in(text) or UNKNOWN_VERSION


def version_output(exe: str, tool: str, flag: str = "--version") -> str | None:
    """`exe <flag>` output, both streams joined, or None after saying why not.

    A tool that cannot be started is not a version this probe can read, so the
    OSError is reported in the caller's own wording and the probe fails.
    """
    try:
        out = subprocess.run(  # noqa: S603 - resolved tool version probe
            [exe, flag], capture_output=True, text=True, check=False
        )
    except OSError as exc:
        print(f"{tool} {flag} failed: {exc}", file=sys.stderr)
        return None
    return out.stdout + out.stderr


def path_probe(name: str) -> int:
    """The `probe` verb for a tool found on PATH as `name`: print its version."""
    exe = shutil.which(name)
    if not exe:
        print(f"{name} not on PATH", file=sys.stderr)
        return 1
    output = version_output(exe, name)
    if output is None:
        return 1
    print(version_or_unknown(output))
    return 0


class AdapterVerbs(NamedTuple):
    probe: Callable[[], int]
    measures: Callable[[], None]
    install_hint: str
    collect: Callable[[str, str, list[str]], int]
    collect_min: int = 2


def dispatch(
    name: str,
    argv: list[str],
    verbs: AdapterVerbs,
) -> int:
    """Run the adapter contract's verb ladder for the adapter called `name`.

    `verbs.collect_min` is how many arguments after `collect` the adapter
    demands before it prints its usage line; the adapters do not agree on the
    figure and each keeps the one it has.
    """
    script = f"{name}.py"
    if not argv:
        print(
            f"usage: {script} probe|measures|collect <language> <measure> <file>...|install_hint",
            file=sys.stderr,
        )
        return 2
    verb, rest = argv[0], argv[1:]
    if verb == "probe":
        return verbs.probe()
    if verb == "measures":
        verbs.measures()
        return 0
    if verb == "install_hint":
        print(verbs.install_hint)
        return 0
    if verb == "collect":
        if len(rest) < verbs.collect_min:
            print(
                f"usage: {script} collect <language> <measure> <file>...",
                file=sys.stderr,
            )
            return 2
        return verbs.collect(rest[0], rest[1], files_from(rest[2:]))
    print(f"{script}: unknown verb {verb}", file=sys.stderr)
    return 2
