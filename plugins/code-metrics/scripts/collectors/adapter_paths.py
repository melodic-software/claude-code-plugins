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

import json
import os
import re
import shutil
import subprocess
import sys
from collections.abc import Callable, Iterable, Iterator
from pathlib import Path
from typing import Any, NamedTuple, cast

MIN_PYTHON = (3, 12) if sys.platform == "win32" else (3, 9)
PATHS_FROM = "--paths-from"
UNKNOWN_VERSION = "unknown-version"
DUP_MIN_TOKENS = "50"
DUP_MIN_LINES = "5"
REPOSITORY_TOOLS = "CODE_METRICS_REPOSITORY_TOOLS"
WINDOWS_WHICH_SKIPS_CWD = "NODEFAULTCURRENTDIRECTORYINEXEPATH"
VERSION = re.compile(r"(\d+\.\d+(?:\.\d+)?)")


def require_python(script: str) -> None:
    """Exit 2 when the interpreter is below the adapter set's floor."""
    if sys.version_info < MIN_PYTHON:
        print(
            f"{script} needs Python {MIN_PYTHON[0]}.{MIN_PYTHON[1]} or later, "
            f"not {sys.version_info[0]}.{sys.version_info[1]}: install it from "
            "https://www.python.org/downloads/ and run the script with it",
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


os.environ[WINDOWS_WHICH_SKIPS_CWD] = "1"


def argv_path(path: str) -> str:
    return path if Path(path).is_absolute() else f"./{path}"


def repository_tool(name: str) -> str | None:
    return local_bin(name) if os.environ.get(REPOSITORY_TOOLS) == "1" else None


def no_tool(name: str) -> str:
    if local_bin(name) is None:
        return f"{name} not on PATH"
    return (
        f"{name} not on PATH; node_modules/.bin/{name} was not run, because it is the "
        f"repository's code: install {name} on PATH, or set {REPOSITORY_TOOLS}=1 "
        "to trust it"
    )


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
    path first, then by the path under the working directory, and then by
    path-segment suffix.
    """
    norm = normalize(location)
    for exact in (norm, normalize(relative_to_cwd(location))):
        if exact in wanted_norm:
            return wanted_norm[exact]
    tails = {norm[index + 1 :] for index, char in enumerate(norm) if char == "/"}
    hits = tails & wanted_norm.keys()
    if len(hits) > 1:
        return next(wanted_norm[key] for key in wanted_norm if key in hits)
    return wanted_norm[hits.pop()] if hits else None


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


def version_output(exe: str, tool: str, flag: str = "--version") -> str | None:
    """`exe <flag>` output, both streams joined, or None after saying why not.

    A tool that cannot be started is not a version this probe can read, so the
    OSError is reported in the caller's own wording and the probe fails.
    """
    try:
        out = subprocess.run(  # noqa: S603 - exe is the user's tool, or one REPOSITORY_TOOLS allows
            [exe, flag], capture_output=True, text=True, check=False
        )
    except OSError as exc:
        print(f"{tool} {flag} failed: {exc}", file=sys.stderr)
        return None
    return out.stdout + out.stderr


def print_version(
    exe: str,
    tool: str,
    flags: tuple[str, ...] = ("--version",),
    fallback: Callable[[str], str] | None = None,
) -> int:
    """Print the first version a flag answers with, else what `fallback` says of
    `exe`, else `unknown-version`. Returns the `probe` verb's exit code."""
    for flag in flags:
        output = version_output(exe, tool, flag)
        if output is None:
            return 1
        found = version_in(output)
        if found is not None:
            print(found)
            return 0
    print(fallback(exe) if fallback else UNKNOWN_VERSION)
    return 0


def path_probe(
    name: str,
    flags: tuple[str, ...] = ("--version",),
    fallback: Callable[[str], str] | None = None,
) -> int:
    """The `probe` verb for a tool found on PATH as `name`: print its version."""
    exe = shutil.which(name)
    if not exe:
        print(f"{name} not on PATH", file=sys.stderr)
        return 1
    return print_version(exe, name, flags, fallback)


def local_bin(name: str) -> str | None:
    """The working directory's own `node_modules/.bin/<name>`, or None."""
    local = Path("node_modules") / ".bin" / name
    if local.is_file() and os.access(local, os.X_OK):
        return str(local.resolve())
    return None


def resolve_eslint() -> str | None:
    return shutil.which("eslint") or repository_tool("eslint")


def eslint_results(
    raw: str, wanted: list[str], rule: str
) -> Iterator[tuple[str, dict[str, Any], Iterator[dict[str, Any]]]]:
    """(path, result, messages of `rule`) for each wanted file in ESLint's JSON."""
    wanted_norm = {normalize(p): p for p in wanted}
    document = json.loads(raw)
    if not isinstance(document, list):
        raise ValueError("eslint --format json did not print an array")
    for entry in cast("list[Any]", document):
        if not isinstance(entry, dict):
            continue
        result = cast("dict[str, Any]", entry)
        path = match_path(result.get("filePath", ""), wanted_norm)
        if path is None:
            continue
        messages = cast("list[dict[str, Any]]", result.get("messages") or [])
        yield path, result, (m for m in messages if m.get("ruleId") == rule)


def dup_min_tokens() -> str:
    return os.environ.get("CODE_METRICS_DUP_MIN_TOKENS") or DUP_MIN_TOKENS


def dup_min_lines() -> int:
    return int_or_none(os.environ.get("CODE_METRICS_DUP_MIN_LINES")) or int(
        DUP_MIN_LINES
    )


def source_lines(path: str) -> list[str]:
    """The lines of `path`, or none when it cannot be read."""
    try:
        with Path(path).open(encoding="utf-8", errors="replace") as handle:
            return handle.read().splitlines()
    except OSError:
        return []


def non_blank(lines: list[str]) -> int:
    return sum(1 for line in lines if line.strip())


def function_line_values(
    lines: list[str], total: int, start: int, end: int
) -> dict[str, Any]:
    """The `function_lines` values for lines `start` to `end` of a file whose
    non-blank line count is `total`."""
    inside = non_blank(lines[start - 1 : end])
    return {
        "function_lines": inside,
        "function_lines_pct": round(100.0 * inside / total, 2) if total else None,
    }


def report_partial(name: str, reason: str) -> None:
    """One line to the dispatcher's partial-reason file, which makes the run row
    `partial`; stderr when the variable is unset (a direct invocation)."""
    target = os.environ.get("CODE_METRICS_PARTIAL_REASON_FILE")
    if target:
        try:
            with Path(target).open("w", encoding="utf-8") as handle:
                handle.write(reason + "\n")
            return
        except OSError as exc:
            print(f"{name}.py: cannot write {target}: {exc}", file=sys.stderr)
    print(f"{name}.py: {reason}", file=sys.stderr)


def emit_rows(rows: Iterable[dict[str, Any]]) -> int:
    for row in rows:
        print(json.dumps(row))
    return 0


def emit_parsed(
    name: str,
    tool: str,
    result: subprocess.CompletedProcess[str],
    parse: Callable[[str], list[dict[str, Any]]],
    errors: tuple[type[Exception], ...],
) -> int:
    """Print the rows `parse` reads from the tool's stdout, or exit code 3 with
    the tool's stderr when it raises one of `errors`."""
    try:
        rows = parse(result.stdout)
    except errors as exc:
        print(
            f"{name}.py: no parseable {tool} output ({exc}); "
            f"stderr: {result.stderr.strip()}",
            file=sys.stderr,
        )
        return 3
    return emit_rows(rows)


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
