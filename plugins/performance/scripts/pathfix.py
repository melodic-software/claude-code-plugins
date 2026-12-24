from __future__ import annotations

import os
import pathlib
import re
import shutil
import subprocess
import sys
from collections.abc import Iterator

MSYS_ROOTED = re.compile(r"^/([A-Za-z])(/.*)?$")
DRIVE_LETTER = re.compile(r"^([A-Za-z]):[/\\](.*)$", re.DOTALL)

ON_WINDOWS = os.name == "nt"


def msys_to_native(value: str) -> str:
    match = MSYS_ROOTED.match(value)
    if not match:
        return value
    drive = match.group(1).upper()
    rest = (match.group(2) or "/").lstrip("/")
    return f"{drive}:\\{rest.replace('/', os.sep)}"


def native_to_msys(value: str) -> str:
    match = DRIVE_LETTER.match(value)
    if not match:
        return value
    drive = match.group(1).lower()
    rest = match.group(2).replace("\\", "/")
    return f"/{drive}/{rest}"


def cygpath_native(value: str) -> str | None:
    if not ON_WINDOWS:
        return None
    tool = shutil.which("cygpath")
    if tool is None:
        return None
    try:
        result = subprocess.run(  # noqa: S603  # false-positive: no shell, and only this file names the program, https://docs.astral.sh/ruff/rules/subprocess-without-shell-equals-true/
            [tool, "-w", value],
            capture_output=True,
            text=True,
            timeout=30,
            check=False,
        )
    except (OSError, subprocess.SubprocessError):
        return None
    if result.returncode != 0:
        return None
    return result.stdout.strip() or None


def spellings(value: str) -> Iterator[str]:
    yield value
    if ON_WINDOWS:
        yield msys_to_native(value)
        converted = cygpath_native(value)
        if converted:
            yield converted
    else:
        yield native_to_msys(value)


def tried(value: str) -> list[str]:
    return list(dict.fromkeys(c for c in spellings(value) if c))


def resolve_existing(value: str) -> tuple[pathlib.Path, str | None]:
    literal = pathlib.Path(value)
    if literal.exists():
        return literal, None
    for candidate in spellings(value):
        if candidate == value:
            continue
        path = pathlib.Path(candidate)
        if path.exists():
            return path, (
                f"path spelling converted: {value!r} does not resolve for this "
                f"interpreter, {candidate!r} does. A native Windows interpreter cannot "
                f"read an MSYS /d/... path, which is the mirror of the rule 6 hazard."
            )
    return literal, None


def resolve_reported(value: str) -> pathlib.Path:
    path, note = resolve_existing(value)
    if note:
        print(f"NOTE: {note}", file=sys.stderr)
    return path


def spellings_message(label: str, value: str) -> str:
    return (
        f"{label} does not exist under any spelling this harness tried: "
        f"{tried(value)}. On a mixed MSYS and native-Windows host the same file has "
        f"two spellings and only one works per interpreter; check which one you meant."
    )


def main(argv: list[str]) -> int:
    if len(argv) != 2:
        print("usage: python pathfix.py <path>", file=sys.stderr)
        return 2
    path, note = resolve_existing(argv[1])
    print(f"on_windows={ON_WINDOWS}")
    print(f"tried={tried(argv[1])}")
    print(f"resolved={path}")
    print(f"note={note}")
    if not path.exists():
        print(spellings_message("the path", argv[1]), file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
